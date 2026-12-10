import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'bgm.dart';
import 'categories.dart';
import 'samples.dart';
import 'screens/detail_screen.dart';
import 'theme.dart';
import 'util.dart';

/// 홈 화면 "테마별 미리보기" 샘플 갤러리 — web SampleGallery 대응.
/// 카테고리 칩(전체+15종) + 실사 사진 줄 + AI 일러스트 줄 + AI 실사사진 줄 (각각 가로 스크롤).
/// 카드 탭 → 실제 상세 화면. 샘플 데이터가 없거나 조회 실패 시 섹션 숨김.
class SampleGallery extends StatefulWidget {
  const SampleGallery({super.key});

  @override
  State<SampleGallery> createState() => _SampleGalleryState();
}

class _SampleGalleryState extends State<SampleGallery> {
  static const _cols =
      'slug,title,event_at,place_name,place_image_url';
  static const _all = '전체';

  List<String> _categories = const [];
  Map<String, Map<String, dynamic>> _rows = const {};
  String _selected = _all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final refs = kSampleInvitations;
      final slugs = [for (final r in refs) r.slug];
      final rows = await Supabase.instance.client
          .from('invitation')
          .select(_cols)
          .inFilter('slug', slugs);
      final map = <String, Map<String, dynamic>>{};
      for (final r in List<Map<String, dynamic>>.from(rows as List)) {
        final slug = r['slug'] as String?;
        if (slug != null) map[slug] = r;
      }
      if (!mounted) return;
      final cats = <String>[];
      for (final r in refs) {
        if (!cats.contains(r.category)) cats.add(r.category);
      }
      // 칩 순서 — 월별 부스트 반영 카테고리 순서 (categories.dart), 목록 외는 뒤로
      final order = orderedCategories();
      int rank(String c) {
        final i = order.indexOf(c);
        return i == -1 ? 1 << 30 : i;
      }

      cats.sort((a, b) => rank(a).compareTo(rank(b)));
      setState(() {
        _categories = cats;
        _rows = map;
      });
    } catch (_) {
      // 조회 실패 — 섹션 숨김 처리만 하고 홈 나머지는 정상 표시
    }
  }

  /// 선택 칩 + kind 기준 표시할 샘플 ref 목록 (DB 행이 있는 것만)
  List<SampleRef> _visibleRefs(String kind) {
    return kSampleInvitations
        .where(
          (r) =>
              r.kind == kind &&
              (_selected == _all || r.category == _selected) &&
              _rows.containsKey(r.slug),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final photos = _visibleRefs('photo');
    final ais = _visibleRefs('ai');
    final aiPhotos = _visibleRefs('ai-photo');
    // 표시할 샘플이 하나도 없으면 섹션 숨김
    if (photos.isEmpty && ais.isEmpty && aiPhotos.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '🙌 이런 모임도 만들 수 있어요',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: kText,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          '나만의 스타일로, 직접 또는 AI로 만들기 — 예시 이미지',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kText),
        ),
        const SizedBox(height: 10),
        // 테마 칩 — 가로 스크롤 (전체 + 카테고리)
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final c = i == 0 ? _all : _categories[i - 1];
              final active = c == _selected;
              return InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: () => setState(() => _selected = c),
                child: Container(
                  width: 96,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? kInk : kCard,
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: active ? kInk : const Color(0xFFE5E0D8),
                    ),
                  ),
                  child: Text(
                    c,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : kSubText,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            '📷 실사 사진',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: kSubText,
            ),
          ),
          const SizedBox(height: 6),
          _SampleRow(refs: photos, rows: _rows),
        ],
        if (ais.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            '🎨 AI 일러스트',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: kSubText,
            ),
          ),
          const SizedBox(height: 6),
          _SampleRow(refs: ais, rows: _rows),
        ],
        if (aiPhotos.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            '📷 AI 실사사진',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: kSubText,
            ),
          ),
          const SizedBox(height: 6),
          _SampleRow(refs: aiPhotos, rows: _rows),
        ],
        const SizedBox(height: 8),
        const Text(
          '🎵 배경음악도 분위기에 맞춰 AI가 추천해줘요',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: kSubText,
          ),
        ),
        const SizedBox(height: 4),
        // BGM 샘플 — 장르별 가로 스크롤, 탭하여 미리듣기
        const _BgmShowcase(),
        const SizedBox(height: 4),
        const Text(
          '※ 샘플 이미지는 예시입니다 · 내 사진 업로드, Pixabay 검색, AI 생성 지원',
          style: TextStyle(fontSize: 10.5, height: 1.4, color: kSubText),
        ),
      ],
    );
  }
}

/// 샘플 카드 한 줄 — 가로 스크롤
class _SampleRow extends StatelessWidget {
  const _SampleRow({required this.refs, required this.rows});

  final List<SampleRef> refs;
  final Map<String, Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    // 카드 2장이 한 화면에 꽉 차게 — 홈 좌우 패딩 20×2 + 카드 간격 10 제외한 절반
    final cardWidth = (MediaQuery.sizeOf(context).width - 50) / 2;
    return SizedBox(
      height: 208,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: refs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) => SizedBox(
          width: cardWidth,
          child: _SampleCard(ref: refs[i], row: rows[refs[i].slug]!),
        ),
      ),
    );
  }
}

/// 샘플 초대장 카드 — 이미지 + 종류 배지 + 제목/일시/장소
class _SampleCard extends StatelessWidget {
  const _SampleCard({required this.ref, required this.row});

  final SampleRef ref;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final imageUrl = row['place_image_url'] as String? ?? '';
    final badge = switch (ref.kind) {
      'ai' => 'AI가 그려주는 감성 초대장',
      'ai-photo' => 'AI가 찍어주는 실사 초대장',
      _ => '✍️ 직접 만든 당신만의 초대장',
    };

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InvitationDetailScreen(invitationId: ref.slug),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E0D8)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 110,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageUrl.isNotEmpty)
                    Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                              ? child
                              : Container(color: const Color(0xFFF0EDE8)),
                      errorBuilder: (_, _, _) =>
                          const _ImageFallback(),
                    )
                  else
                    const _ImageFallback(),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: kInk.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (row['title'] as String?) ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: kText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatEventAt(row['event_at'] as String?),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: kSubText),
                  ),
                  if ((row['place_name'] as String?)?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 2),
                    Text(
                      '📍 ${row['place_name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: kSubText),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF0EDE8),
      child: const Center(
        child: Icon(Icons.image_outlined, color: kSubText, size: 28),
      ),
    );
  }
}

/// BGM 샘플 쇼케이스 — 장르당 1곡씩, 가로 1줄 스크롤, 탭하여 미리듣기.
/// 하나의 AudioPlayer로 동시 재생 1개만 유지한다.
class _BgmShowcase extends StatefulWidget {
  const _BgmShowcase();

  @override
  State<_BgmShowcase> createState() => _BgmShowcaseState();
}

class _BgmShowcaseState extends State<_BgmShowcase> {
  final AudioPlayer _player = AudioPlayer();
  String? _playingId;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle(BgmTrack track) async {
    final url = bgmUrl(track.id);
    if (url == null) return;
    try {
      if (_playingId == track.id) {
        await _player.stop();
        if (mounted) setState(() => _playingId = null);
      } else {
        await _player.stop();
        await _player.setReleaseMode(ReleaseMode.loop);
        await _player.play(UrlSource(url));
        if (mounted) setState(() => _playingId = track.id);
      }
    } catch (_) {
      if (mounted) setState(() => _playingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 장르별 첫 트랙 1곡씩 — bgmTracksByGenre() 순서 유지
    final samples = [
      for (final g in bgmTracksByGenre())
        if (g.tracks.isNotEmpty) g.tracks.first,
    ];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: samples.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final t = samples[i];
          final playing = _playingId == t.id;
          return InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () => _toggle(t),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: playing ? kInk : kCard,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: playing ? kInk : const Color(0xFFE5E0D8),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    playing
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    size: 15,
                    color: playing ? Colors.white : kSubText,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      t.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: playing ? Colors.white : kText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
