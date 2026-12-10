import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

/// 초대장 배경음악(BGM) 카탈로그 — Cloudflare R2 `wslrun-images/bgm/`의 mp3.
/// Pixabay Content License + Mixkit Free License 음원 (출처 표기 불필요,
/// 상업적 사용 가능). web/src/lib/bgm.ts와 동일한 트랙 id/라벨을 유지해야 한다.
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
  // 잔잔한 어쿠스틱
  BgmTrack('acoustic-background', '잔잔한 어쿠스틱', 'acoustic'),
  BgmTrack('garden-party', '가든 파티', 'acoustic'),
  BgmTrack('acoustic-guitar', '어쿠스틱 기타', 'acoustic'),
  // 경쾌한 팝/비트
  BgmTrack('upbeat-corporate', '경쾌한 팝', 'pop'),
  BgmTrack('upbeat-music', '신나는 비트', 'pop'),
  BgmTrack('dance-with-me', '함께 춤춰요', 'pop'),
  BgmTrack('pop-mix', '팝 믹스', 'pop'),
  BgmTrack('party-music', '파티 믹스', 'pop'),
  BgmTrack('party-music-2', '파티 업템포', 'pop'),
  BgmTrack('club-party', '클럽 파티', 'pop'),
  BgmTrack('dance-music', '댄스 비트', 'pop'),
  BgmTrack('business-event', '비즈니스 이벤트', 'pop'),
  BgmTrack('festival-dance', '페스티벌 댄스', 'pop'),
  BgmTrack('sport-beat', '스포츠 비트', 'pop'),
  BgmTrack('sport-music', '스포츠 믹스', 'pop'),
  // 재즈/라운지
  BgmTrack('jazz-club', '한잔의 재즈', 'jazz'),
  BgmTrack('exhibition', '전시회 산책', 'jazz'),
  BgmTrack('ask-the-question', '느린 재즈', 'jazz'),
  BgmTrack('jazz-restaurant', '재즈 레스토랑', 'jazz'),
  BgmTrack('night-piano', '나이트 피아노', 'jazz'),
  BgmTrack('excursion-nights', '익스커션 나이트', 'jazz'),
  // 자연/앰비언트
  BgmTrack('melody-of-nature', '맑은 자연의 멜로디', 'nature'),
  BgmTrack('rain-desert-sky', '사막의 비', 'nature'),
  BgmTrack('nature-ambient', '자연의 숨결', 'nature'),
  // 감성/오케스트라
  BgmTrack('violins-in-the-mist', '감성적인 바이올린', 'emotional'),
  BgmTrack('celtic-violin', '켈틱 바이올린', 'emotional'),
  BgmTrack('autumn-violin', '가을의 바이올린', 'emotional'),
  // 어린이/파티
  BgmTrack('family-picnic', '가족 소풍', 'kids'),
  BgmTrack('carnival-joy', '카니발 조이', 'kids'),
  BgmTrack('smile-booth', '스마일 부스', 'kids'),
  // 생일/이벤트
  BgmTrack('happy-birthday', '생일 축하', 'special'),
  BgmTrack('birthday-tune', '생일 팡파레', 'special'),
  BgmTrack('halloween-party', '할로윈 파티', 'special'),
  // 로파이/칩텝
  BgmTrack('work-study', '공부/작업 믹스', 'lofi'),
  BgmTrack('lofi-study', '로파이 스터디', 'lofi'),
  BgmTrack('silent-night-lights', '사일런트 나이트', 'lofi'),
  // 클래식
  BgmTrack('eternal-classic', '이터널 클래식', 'classical'),
  BgmTrack('my-classic', '마이 클래식', 'classical'),
  BgmTrack('classic-piano', '클래식 피아노', 'classical'),
  // 록/밴드
  BgmTrack('new-year-rock', '새해 인디 록', 'rock'),
  BgmTrack('sport-rock-trailer', '스포츠 록', 'rock'),
  BgmTrack('dirty-rock', '더티 록', 'rock'),
  // 라틴/살사
  BgmTrack('afrobeats-party', '아프로비트 파티', 'latin'),
  // 시네마틱
  BgmTrack('promo-teaser', '프로모 티저', 'cinematic'),
  BgmTrack('safe-trip', '세이프 트립', 'cinematic'),
  // 명상/스파
  BgmTrack('binaural-nature', '바이노럴 네이처', 'spa'),
  // 크리스마스/홀리데이
  BgmTrack('christmas-event', '크리스마스 이벤트', 'holiday'),
  BgmTrack('happy-new-year', '해피 뉴 이어', 'holiday'),
  // 웨딩/로맨스
  BgmTrack('wedding', '웨딩', 'wedding'),
  BgmTrack('wedding-2', '웨딩 모던', 'wedding'),
  BgmTrack('beautiful-wedding', '아름다운 웨딩', 'wedding'),
  // ── 추가 샘플 (Mixkit Free License) ──
  BgmTrack('serene-view', '세련된 풍경', 'acoustic'),
  BgmTrack('secret-garden', '비밀의 정원', 'acoustic'),
  BgmTrack('beautiful-dream', '아름다운 꿈', 'emotional'),
  BgmTrack('sun-and-his-daughter', '태양과 딸', 'emotional'),
  BgmTrack('valley-sunset', '계곡의 석양', 'cinematic'),
  BgmTrack('spirit-in-the-woods', '숲속의 숨결', 'nature'),
  BgmTrack('forest-treasure', '숲의 보물', 'nature'),
  BgmTrack('wedding-01', '웨딩 01', 'wedding'),
  BgmTrack('romantic', '로맨틱', 'wedding'),
  BgmTrack('gimme-that-groove', '그루브', 'pop'),
  BgmTrack('pop-05', '팝 05', 'pop'),
  BgmTrack('games-worldbeat', '게임 월드비트', 'kids'),
  BgmTrack('a-very-happy-christmas', '메리 크리스마스', 'holiday'),
  BgmTrack('sleepy-cat', '슬리피 캣', 'lofi'),
  BgmTrack('latin-lovers', '라틴 러버스', 'latin'),
  BgmTrack('island-beat', '아일랜드 비트', 'latin'),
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

/// 장르별 분위기 키워드 — 카테고리/인사말 키워드와 매칭해 장르를 추천하고,
/// 해당 장르의 트랙 중 하나를 랜덤으로 고른다 (web/src/lib/bgm.ts와 동일 규칙)
const _bgmSuggestKeywords = {
  'special': ['생일', 'birthday', '돌잔치', '환갑', '회혼', '할로윈', 'halloween', '기념일', '개업', '입학', '졸업', '기념식'],
  'holiday': ['크리스마스', 'christmas', '연말', '송년회', '새해', 'new year'],
  'wedding': ['결혼', '웨딩', '청첩', '예식', '프로포즈', '발렌타인', '로맨틱', '커플', '데이트'],
  'jazz': ['회식', '술', '카페', '브런치', '와인', '술집', '이자카야', '전시', '공연', '갤러리', '미술관'],
  'pop': ['스포츠', '운동', '축구', '농구', '동호회', '러닝', '마라톤', '파티', '동창회', '페스티벌', '축제'],
  'acoustic': ['독서', '소규모', '모임', '차', '티타임', '아침'],
  'kids': ['소풍', '피크닉', '가족', '어린이', '보드게임', '캠핑', '나들이', '아이'],
  'nature': ['캠핑', '등산', '트레킹', '자연', '한강', '드라이브', '야외'],
  'emotional': ['감성', '잔잔', '아련', '슬픔', '이별'],
  'lofi': ['공부', '작업', '늦은밤', '새벽', '야간', 'homework', 'study', 'lofi'],
  'classical': ['클래식', '피아노', '오케스트라', '연주회', '격식'],
  'rock': ['록', '밴드', '콘서트', '라이브'],
  'latin': ['라틴', '살사', '레게톤', '댄스', '춤'],
  'cinematic': ['시네마', '영상', '예고편', '여행', '브이로그'],
  'spa': ['요가', '명상', '힐링', '스파', '웰니스', '릴렉스'],
};

final _suggestRng = math.Random();

/// 카테고리+키워드 텍스트에서 가장 어울리는 BGM 장르를 찾고,
/// 그 장르의 트랙 중 하나를 랜덤으로 반환한다 (항상 SOMETHING 선택).
String suggestBgm(String context) {
  final text = context.toLowerCase();
  var bestGenre = '';
  var bestScore = 0;
  _bgmSuggestKeywords.forEach((genre, kws) {
    final score = kws.where(text.contains).length;
    if (score > bestScore) {
      bestScore = score;
      bestGenre = genre;
    }
  });
  final pool = bgmTracks
      .where((t) => t.genre == (bestGenre.isEmpty ? 'acoustic' : bestGenre))
      .toList();
  final pick = pool.isNotEmpty ? pool : bgmTracks;
  return pick[_suggestRng.nextInt(pick.length)].id;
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
