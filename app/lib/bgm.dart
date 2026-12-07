/// 초대장 배경음악(BGM) 카탈로그 — Supabase Storage `bgm` public 버킷의 mp3.
/// Pixabay Content License 음원 (출처 표기 불필요, 상업적 사용 가능).
/// web/src/lib/bgm.ts와 동일한 트랙 id/라벨을 유지해야 한다.
class BgmTrack {
  const BgmTrack(this.id, this.label);
  final String id;
  final String label;
}

const bgmTracks = [
  BgmTrack('acoustic-background', '잔잔한 어쿠스틱'),
  BgmTrack('melody-of-nature', '맑은 자연의 멜로디'),
  BgmTrack('violins-in-the-mist', '감성적인 바이올린'),
  BgmTrack('upbeat-corporate', '경쾌한 팝'),
  BgmTrack('upbeat-music', '신나는 비트'),
  BgmTrack('jazz-club', '한잔의 재즈'),
  BgmTrack('garden-party', '가든 파티'),
  BgmTrack('family-picnic', '가족 소풍'),
  BgmTrack('exhibition', '전시회 산책'),
  BgmTrack('happy-birthday', '생일 축하'),
];

/// Supabase 프로젝트 URL — main.dart의 SUPABASE_URL dart-define과 동일 값
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');

/// 트랙 id → 공개 mp3 URL. 카탈로그에 없는 id는 null.
String? bgmUrl(String? id) {
  if (id == null ||
      _supabaseUrl.isEmpty ||
      !bgmTracks.any((t) => t.id == id)) {
    return null;
  }
  return '$_supabaseUrl/storage/v1/object/public/bgm/$id.mp3';
}
