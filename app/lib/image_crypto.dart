import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;

import 'e2ee.dart';

/// 장소 사진 E2EE 처리 — 웹(processPlaceImage)과 동일 결과물
/// 워터마크 burn-in → 풀사이즈(1600) JPEG + 미리보기(800) JPEG → AES-GCM 암호화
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

const _wmRefWidth = 800.0;
const _wmRefHeight = 240.0;

img.Image? _overlay;

Future<img.Image> _loadOverlay() async {
  final cached = _overlay;
  if (cached != null) return cached;
  final data = await rootBundle.load('assets/watermark_overlay.png');
  final decoded = img.decodeImage(data.buffer.asUint8List());
  if (decoded == null) throw StateError('watermark overlay decode failed');
  return _overlay = decoded;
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

Future<ProcessedPlaceImage> processPlaceImage(Uint8List bytes) async {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('image decode failed');
  final overlay = await _loadOverlay();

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
