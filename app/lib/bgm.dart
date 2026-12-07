import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

/// 초대장 배경음악(BGM) 카탈로그 — Cloudflare R2 `wslrun-images/bgm/`의 mp3.
/// Pixabay Content License 음원 (출처 표기 불필요, 상업적 사용 가능).
/// web/src/lib/bgm.ts와 동일한 트랙 id/라벨을 유지해야 한다.
class BgmTrack {
  const BgmTrack(this.id, this.label, this.genre);
  final String id;
  final String label;
  // 장르 — bgmGenres의 id. 드롭다운을 장르별로 그룹핑
  final String genre;
}

/// 장르 정의 — 순서가 UI 표시 순서 (web/src/lib/bgm.ts의 BGM_GENRES와 동일)
const bgmGenres = [
  ('acoustic', '잔잔한 어쿠스틱'),
  ('pop', '경쾌한 팝/비트'),
  ('jazz', '재즈/라운지'),
  ('nature', '자연/앰비언트'),
  ('emotional', '감성/오케스트라'),
  ('kids', '어린이/파티'),
  ('special', '생일/이벤트'),
  ('lofi', '로파이/칩텝'),
  ('classical', '클래식'),
  ('rock', '록/밴드'),
  ('latin', '라틴/살사'),
  ('cinematic', '시네마틱'),
  ('spa', '명상/스파'),
  ('holiday', '크리스마스/홀리데이'),
  ('wedding', '웨딩/로맨스'),
];

const bgmTracks = [
  BgmTrack('acoustic-background', '잔잔한 어쿠스틱', 'acoustic'),
  BgmTrack('garden-party', '가든 파티', 'acoustic'),
  BgmTrack('upbeat-corporate', '경쾌한 팝', 'pop'),
  BgmTrack('upbeat-music', '신나는 비트', 'pop'),
  BgmTrack('jazz-club', '한잔의 재즈', 'jazz'),
  BgmTrack('exhibition', '전시회 산책', 'jazz'),
  BgmTrack('melody-of-nature', '맑은 자연의 멜로디', 'nature'),
  BgmTrack('violins-in-the-mist', '감성적인 바이올린', 'emotional'),
  BgmTrack('family-picnic', '가족 소풍', 'kids'),
  BgmTrack('happy-birthday', '생일 축하', 'special'),
];

/// 장르별 그룹핑 — bgmGenres 순서 유지, 트랙은 카탈로그 순서 유지
/// (web bgmTracksByGenre()와 동일 규칙)
List<({String genre, String label, List<BgmTrack> tracks})> bgmTracksByGenre() {
  return [
    for (final g in bgmGenres)
      (
        genre: g.$1,
        label: g.$2,
        tracks: bgmTracks.where((t) => t.genre == g.$1).toList(),
      ),
  ].where((g) => g.tracks.isNotEmpty).toList();
}

/// R2 공개 URL base — web/src/lib/r2.ts의 R2_PUBLIC_BASE와 동일 값 (공개 정보)
const _r2Base = 'https://img.thinkthenrun.com';

/// 트랙 id → 공개 mp3 URL. 카탈로그에 없는 id는 null.
String? bgmUrl(String? id) {
  if (id == null || !bgmTracks.any((t) => t.id == id)) {
    return null;
  }
  return '$_r2Base/bgm/$id.mp3';
}

/// 트랙별 분위기 키워드 — 카테고리/인사말 키워드와 매칭해 자동 추천
/// (web/src/lib/bgm.ts의 BGM_SUGGEST_KEYWORDS와 동일하게 유지)
const _bgmSuggestKeywords = {
  'happy-birthday': ['생일', 'birthday', '돌잔치', '환갑'],
  'jazz-club': ['회식', '술', '카페', '브런치', '와인', '술집', '이자카야'],
  'upbeat-music': ['스포츠', '운동', '축구', '농구', '동호회', '러닝', '마라톤'],
  'upbeat-corporate': ['연말', '크리스마스', '파티', '동창회', '송년회'],
  'garden-party': ['파티', '피크닉', '소풍', '가든', '당일치기', '야유회', '룸파티'],
  'family-picnic': ['소풍', '피크닉', '가족', '어린이', '보드게임', '캠핑', '나들이'],
  'melody-of-nature': ['캠핑', '등산', '트레킹', '자연', '당일치기', '한강', '드라이브'],
  'acoustic-background': ['독서', '카페', '브런치', '소규모', '모임', '차', '티타임'],
  'exhibition': ['전시', '공연', '영화', '독서', '갤러리', '미술관', '전시회'],
  'violins-in-the-mist': ['크리스마스', '연말', '로맨틱', '감성', '결혼', '프로포즈', '발렌타인'],
};

/// 카테고리+키워드 텍스트에서 가장 어울리는 BGM 트랙 id 추천.
/// 매칭 없으면 무난한 잔잔한 어쿠스틱 반환 (항상 SOMETHING 선택).
String suggestBgm(String context) {
  final text = context.toLowerCase();
  var best = 'acoustic-background';
  var bestScore = 0;
  _bgmSuggestKeywords.forEach((id, kws) {
    final score = kws.where(text.contains).length;
    if (score > bestScore) {
      bestScore = score;
      best = id;
    }
  });
  return best;
}

/// BGM 미리듣기 버튼 — 생성 폼의 드롭다운 옆에 배치.
/// [trackId]가 바뀌거나 위젯이 사라지면 재생을 멈춘다.
class BgmPreviewButton extends StatefulWidget {
  const BgmPreviewButton({super.key, required this.trackId});
  final String? trackId;

  @override
  State<BgmPreviewButton> createState() => _BgmPreviewButtonState();
}

class _BgmPreviewButtonState extends State<BgmPreviewButton> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;

  @override
  void didUpdateWidget(covariant BgmPreviewButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId) _stop();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _stop() async {
    await _player.stop();
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _toggle() async {
    final url = bgmUrl(widget.trackId);
    if (url == null) return;
    try {
      if (_playing) {
        await _stop();
      } else {
        await _player.setReleaseMode(ReleaseMode.loop);
        await _player.play(UrlSource(url));
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: widget.trackId == null ? null : _toggle,
      icon: Icon(
        _playing ? Icons.pause_circle_outline : Icons.play_circle_outline,
        size: 18,
      ),
      label: Text(_playing ? '정지' : '듣기'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
    );
  }
}
