import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import 'e2ee.dart';

/// 장소 사진 E2EE 처리 — 웹(processPlaceImage)과 동일 결과물
/// 워터마크("PHOTOGRAPH" + 모임 이름) burn-in → 풀사이즈(1600) JPEG +
/// 픽셀화(장변 64px 모자이크)+대각선 반복 워터마크 미리보기(800) JPEG → AES-GCM 암호화
class ProcessedPlaceImage {
  const ProcessedPlaceImage({
    required this.previewBytes,
    required this.encBytes,
    required this.keyB64,
    required this.fullBytes,
  });

  /// ~800px 픽셀화+대각선워터마크 JPEG — OG/카톡 미리보기 허용 시 업로드용
  final Uint8List previewBytes;

  /// 워터마크된 풀사이즈(1600) JPEG — Public 경로 업로드용 (암호화 없음)
  final Uint8List fullBytes;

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

  // 외곽선 — 밝은 배경에서도 보이도록 8방향 어두운 외곽선 처리 후 흰색 본문
  const outlineOffsets = [
    Offset(2, 0),
    Offset(-2, 0),
    Offset(0, 2),
    Offset(0, -2),
    Offset(1.4, 1.4),
    Offset(-1.4, -1.4),
    Offset(1.4, -1.4),
    Offset(-1.4, 1.4),
  ];
  for (final o in outlineOffsets) {
    draw(0x80000000, o.dx, o.dy); // 외곽선 (검정 50%)
  }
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

// Private 미리보기 — 웹(e2ee.ts drawPixelatedPreview)과 동일 규격
const _previewPixelDim = 64;
const _previewWatermarkFallback = 'PRIVATE';
const _diagonalAngle = -36.0 * 3.141592653589793 / 180.0;
const _diagonalFontSize = 30.0;
const _diagonalStepY = 150.0;

// 대각선 워터마크 텍스트를 한 장의 타일 이미지로 렌더링
Future<ui.Image> _renderWatermarkTile(String text) async {
  await _ensureFonts();
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        fontFamily: _penFamily,
        fontSize: _diagonalFontSize,
        fontWeight: FontWeight.w600,
        height: 1.0,
        color: Color(0xFFFFFFFF),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final w = (tp.width + 80).ceil();
  final h = (_diagonalFontSize * 1.6).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  tp.paint(canvas, Offset(40, (h - tp.height) / 2));
  tp.dispose();
  final picture = recorder.endRecording();
  final imgOut = await picture.toImage(w, h);
  picture.dispose();
  return imgOut;
}

/// 픽셀화된 미리보기 위에 대각선 반복 워터마크를 합성 — 웹과 동일한 시각 결과
Future<img.Image> _pixelatedPreview(img.Image src, String title) async {
  final scale = _previewPixelDim /
      (src.width > src.height ? src.width : src.height).clamp(1, 1 << 30);
  final pw = (src.width * scale).round().clamp(1, 1 << 20);
  final ph = (src.height * scale).round().clamp(1, 1 << 20);
  final small = img.copyResize(
    src,
    width: pw,
    height: ph,
    interpolation: img.Interpolation.linear,
  );
  final base = img.copyResize(
    small,
    width: 800,
    height: (800 * ph / pw).round().clamp(1, 1 << 20),
    interpolation: img.Interpolation.nearest,
  );

  final text = _sanitizeTitle(title).isEmpty
      ? _previewWatermarkFallback
      : _sanitizeTitle(title);
  final tile = await _renderWatermarkTile(text);

  // 회전된 좌표계에서 타일을 반복 배치 — 캔버스 크기는 타일 격자 영역
  final tileW = tile.width.toDouble();
  final tileH = tile.height.toDouble();
  // 회전 후 필요 영역 추정 — 이미지 대각선 길이 기준으로 여유있게
  final diag = math.sqrt(
    base.width * base.width + base.height * base.height,
  );

  final gridW = (diag * 1.6).ceil();
  final gridH = gridW;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.save();
  canvas.translate(base.width / 2, base.height / 2);
  canvas.rotate(_diagonalAngle);
  final stepX = tileW + 80;
  canvas.saveLayer(
    Rect.fromLTWH(-gridW / 2, -gridH / 2, gridW.toDouble(), gridH.toDouble()),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  for (var y = -gridH / 2; y < gridH / 2; y += _diagonalStepY) {
    for (var x = -gridW / 2; x < gridW / 2; x += stepX) {
      canvas.drawImageRect(
        tile,
        Rect.fromLTWH(0, 0, tileW, tileH),
        Rect.fromLTWH(x.toDouble(), y.toDouble(), tileW, tileH),
        Paint()..color = const Color(0x4DFFFFFF), // ~30% 알파
      );
    }
  }
  canvas.restore();
  canvas.restore();
  final picture = recorder.endRecording();
  final rendered = await picture.toImage(base.width, base.height);
  picture.dispose();
  final png = await rendered.toByteData(format: ui.ImageByteFormat.png);
  rendered.dispose();
  tile.dispose();
  final overlay = img.decodePng(png!.buffer.asUint8List());
  if (overlay == null) return base;
  return img.compositeImage(base, overlay);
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
  final preview = await _pixelatedPreview(decoded, title);

  final fullJpeg = Uint8List.fromList(img.encodeJpg(full, quality: 85));
  final previewJpeg = Uint8List.fromList(img.encodeJpg(preview, quality: 82));

  final keyB64 = await generateImageKey();
  final encBytes = await encryptBytes(fullJpeg, keyB64);

  return ProcessedPlaceImage(
    previewBytes: previewJpeg,
    fullBytes: fullJpeg,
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
