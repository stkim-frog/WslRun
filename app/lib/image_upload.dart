import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'util.dart';

/// R2 이미지 공개 URL base — 웹 src/lib/r2.ts의 R2_PUBLIC_BASE와 동일 값
const r2ImageBase = 'https://img.thinkthenrun.com';

class UploadedImage {
  const UploadedImage({required this.url, required this.path});
  final String url;
  final String path;
}

/// 이미지 바이트를 웹 /api/image-upload 경유로 R2에 업로드.
/// kind: preview(E2EE 미리보기) / enc(암호문) / share(공유용) / public(공개)
Future<UploadedImage?> uploadImageBytes(
  String kind,
  Uint8List bytes,
  String contentType,
) async {
  try {
    final res = await http.post(
      Uri.parse('$siteUrl/api/image-upload'),
      headers: {'Content-Type': contentType, 'x-upload-kind': kind},
      body: bytes,
    );
    if (res.statusCode != 200) return null;
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (j['ok'] != true) return null;
    return UploadedImage(
      url: j['url'] as String? ?? '',
      path: j['path'] as String? ?? '',
    );
  } catch (_) {
    return null;
  }
}

/// E2EE 암호문 다운로드 — R2 공개 URL(암호문이라 공개돼도 내용 노출 없음)
Future<Uint8List?> downloadEncImage(String encPath) async {
  try {
    final res = await http.get(Uri.parse('$r2ImageBase/$encPath'));
    if (res.statusCode != 200) return null;
    return res.bodyBytes;
  } catch (_) {
    return null;
  }
}

class AiGalleryImage {
  const AiGalleryImage({required this.name, required this.url});
  final String name;
  final String url;
}

/// AI 생성 이미지 갤러리 — 웹 /api/ai-images (R2 ai/ prefix)
Future<List<AiGalleryImage>> fetchAiImages() async {
  try {
    final res = await http.get(Uri.parse('$siteUrl/api/ai-images'));
    if (res.statusCode != 200) return const [];
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final list = j['images'] as List? ?? const [];
    return list
        .map(
          (e) => AiGalleryImage(
            name: e['name'] as String? ?? '',
            url: e['url'] as String? ?? '',
          ),
        )
        .where((e) => e.url.isNotEmpty)
        .toList();
  } catch (_) {
    return const [];
  }
}
