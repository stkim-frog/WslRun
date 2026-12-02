import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import 'e2ee.dart';

/// 장소 사진 E2EE 처리 — 웹(processPlaceImage)과 동일 결과물
/// 워터마크("PHOTOGRAPH" + 모임 이름) burn-in → 풀사이즈(1600) JPEG +
/// 미리보기(800) JPEG → AES-GCM 암호화
class ProcessedPlaceImage {
  const ProcessedPlaceImage({
    required this.previewBytes,
    required this.encBytes,
    required this.keyB64,
  });

  /// ~800px 워터마크 JPEG — 공개 버킷 업로드용 (OG/카톡/목록)
  final Uint8List previewBytes;

  /// AES-GCM 암호문 (nonce||ct||tag) — private 버킷 업로드용
  final Uint8List encBytes;

  /// base64url 이미지 키 — 공유 링크 #k= fragment 또는 로컬 저장
  final String keyB64;
}

// 오버레이 기준 크기 — 웹 WM_LAYOUT(watermark.ts)과 동일 규격
const _wmRefWidth = 800.0;
const _wmRefHeight = 240.0;
const _scriptSize = 46.0;
const _scriptBaselineY = 100.0;
const _scriptCenterX = 400.0;
const _penMaxSize = 52.0;
const _penMinSize = 20.0;
const _penMaxWidth = 540.0;
const _penRightX = 752.0;
const _penBaselineY = 170.0;
const _titleMaxChars = 24;

const _scriptFamily = 'WmScript';
const _penFamily = 'WmPen';

Future<void>? _fontsReady;

Future<void> _ensureFonts() {
  return _fontsReady ??= () async {
    final script = FontLoader(_scriptFamily)
      ..addFont(rootBundle.load('assets/fonts/GreatVibes.ttf'));
    final pen = FontLoader(_penFamily)
      ..addFont(rootBundle.load('assets/fonts/NanumPenScript.ttf'));
    await Future.wait([script.load(), pen.load()]);
  }();
}

String _sanitizeTitle(String title) {
  final t = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = t.runes.toList();
  if (runes.length <= _titleMaxChars) return t;
  return '${String.fromCharCodes(runes.take(_titleMaxChars - 1))}…';
}

// 폭 측정용 TextPainter — 색상은 무관
TextPainter _measureText(String text, String family, double size) {
  return TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: family, fontSize: size, height: 1.0),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

// 한 줄 텍스트 렌더링 — 검정 그림자(+1.5,+2) 후 흰색 본문.
// right/center 정렬은 anchorX 기준, baselineY는 알파벳 베이스라인.
void _drawTextLine(
  Canvas canvas,
  String text,
  String family,
  double size,
  double anchorX,
  double baselineY, {
  required bool right,
  required bool center,
  required double alpha,
}) {
  void draw(int argb, double dx, double dy) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: size,
          height: 1.0,
          color: Color(argb),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = right
        ? anchorX - tp.width
        : center
            ? anchorX - tp.width / 2
            : anchorX;
    final y = baselineY -
        tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.paint(canvas, Offset(x + dx, y + dy));
    tp.dispose();
  }

  draw(0x4D000000, 1.5, 2); // 그림자
  final a = (alpha * 255).round();
  draw(0xFFFFFF | (a << 24), 0, 0); // 본문
}

/// 800x240 투명 PNG 오버레이 — "PHOTOGRAPH" + 모임 이름 (웹/서버와 동일 레이아웃)
Future<img.Image> _renderOverlay(String title) async {
  await _ensureFonts();
  final t = _sanitizeTitle(title);

  // 제목 길이에 맞춰 폰트 크기 결정
  var penSize = _penMaxSize;
  {
    final tp = _measureText(t, _penFamily, penSize);
    if (tp.width > _penMaxWidth) {
      penSize = (_penMaxSize * _penMaxWidth / tp.width)
          .floorToDouble()
          .clamp(_penMinSize, _penMaxSize);
    }
    tp.dispose();
  }

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  _drawTextLine(
    canvas,
    'PHOTOGRAPH',
    _scriptFamily,
    _scriptSize,
    _scriptCenterX,
    _scriptBaselineY,
    right: false,
    center: true,
    alpha: 0.8,
  );
  _drawTextLine(
    canvas,
    t,
    _penFamily,
    penSize,
    _penRightX,
    _penBaselineY,
    right: true,
    center: false,
    alpha: 0.82,
  );

  final picture = recorder.endRecording();
  final rendered = await picture.toImage(_wmRefWidth.round(), _wmRefHeight.round());
  picture.dispose();
  final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
  rendered.dispose();
  final decoded = img.decodePng(data!.buffer.asUint8List());
  if (decoded == null) throw StateError('watermark render decode failed');
  return decoded;
}

img.Image _resize(img.Image src, int maxDim) {
  final scale =
      (maxDim / (src.width > src.height ? src.width : src.height))
          .clamp(0.0, 1.0);
  return img.copyResize(
    src,
    width: (src.width * scale).round().clamp(1, 1 << 20),
    height: (src.height * scale).round().clamp(1, 1 << 20),
    interpolation: img.Interpolation.cubic,
  );
}

/// 서버/웹과 동일 규칙: 폭 비례 스케일, 높이 ≤ 50% 제약, 우하단 합성
img.Image _watermark(img.Image base, img.Image overlay) {
  final w = base.width.toDouble();
  final h = base.height.toDouble();
  final scale = [w / _wmRefWidth, (h / _wmRefHeight) * 0.5]
      .reduce((a, b) => a < b ? a : b);
  final ow = (_wmRefWidth * scale).round();
  final oh = (_wmRefHeight * scale).round();
  final scaled = img.copyResize(
    overlay,
    width: ow,
    height: oh,
    interpolation: img.Interpolation.linear,
  );
  return img.compositeImage(
    base,
    scaled,
    dstX: base.width - ow,
    dstY: base.height - oh,
  );
}

Future<ProcessedPlaceImage> processPlaceImage(
  Uint8List bytes,
  String title,
) async {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('image decode failed');
  final overlay = await _renderOverlay(title);

  final full = _watermark(_resize(decoded, 1600), overlay);
  final preview = _watermark(_resize(decoded, 800), overlay);

  final fullJpeg = Uint8List.fromList(img.encodeJpg(full, quality: 85));
  final previewJpeg = Uint8List.fromList(img.encodeJpg(preview, quality: 80));

  final keyB64 = await generateImageKey();
  final encBytes = await encryptBytes(fullJpeg, keyB64);

  return ProcessedPlaceImage(
    previewBytes: previewJpeg,
    encBytes: encBytes,
    keyB64: keyB64,
  );
}

/// 암호문 바이트 → 복호화된 JPEG 바이트 (실패 시 null)
Future<Uint8List?> decryptPlaceImage(
  Uint8List encBytes,
  String keyB64,
) async {
  try {
    return await decryptBytes(encBytes, keyB64);
  } catch (_) {
    return null;
  }
}
