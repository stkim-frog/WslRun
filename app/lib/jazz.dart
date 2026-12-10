import 'dart:convert';
import 'dart:io';

/// 재즈 연주(듣기 전용) 카탈로그 — R2 `jazz/tracks.json`에서 로드.
/// mp3는 `jazz/<id>.mp3` (Mixkit/Incompetech 무료 라이선스 소스).
/// web/src/lib/jazz.ts와 동일한 URL/스키마를 유지해야 한다.
class JazzTrack {
  const JazzTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.length,
  });

  final String id;
  final String title;
  final String artist;
  final String length;

  factory JazzTrack.fromJson(Map<String, dynamic> j) => JazzTrack(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    artist: j['artist'] as String? ?? '',
    length: j['length'] as String? ?? '',
  );
}

const _r2Base = 'https://img.thinkthenrun.com';
const _catalogUrl = '$_r2Base/jazz/tracks.json';

String jazzUrl(String id) => '$_r2Base/jazz/$id.mp3';

/// 카탈로그 fetch — 실패 시 null (호출부에서 재시도/에러 표시)
Future<List<JazzTrack>?> fetchJazzTracks() async {
  try {
    final client = HttpClient();
    final req = await client.getUrl(Uri.parse(_catalogUrl));
    final res = await req.close().timeout(const Duration(seconds: 20));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final list = jsonDecode(body);
    if (list is! List) return null;
    return list
        .whereType<Map<String, dynamic>>()
        .map(JazzTrack.fromJson)
        .where((t) => t.id.isNotEmpty)
        .toList();
  } catch (_) {
    return null;
  }
}
