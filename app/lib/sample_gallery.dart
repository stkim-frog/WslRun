import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'samples.dart';
import 'screens/detail_screen.dart';
import 'theme.dart';
import 'util.dart';

/// 홈 화면 "테마별 미리보기" 샘플 갤러리 — web SampleGallery 대응.
/// 카테고리 칩 + 샘플 초대장 카드(실사/AI 나란히). 카드 탭 → 실제 상세 화면.
/// 샘플 데이터가 없거나 조회 실패 시 섹션 자체를 숨긴다.
class SampleGallery extends StatefulWidget {
  const SampleGallery({super.key});

  @override
  State<SampleGallery> createState() => _SampleGalleryState();
}

class _SampleGalleryState extends State<SampleGallery> {
  static const _cols =
      'slug,title,event_at,place_name,place_image_url';

  List<({String category, List<SampleRef> refs})> _groups = const [];
  Map<String, Map<String, dynamic>> _rows = const {};
  String? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final groups = samplesByCategory();
      final slugs = [for (final g in groups) ...g.refs.map((r) => r.slug)];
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
      setState(() {
        _groups = groups;
        _rows = map;
        _selected = groups.isEmpty ? null : groups.first.category;
      });
    } catch (_) {
      // 조회 실패 — 섹션 숨김 처리만 하고 홈 나머지는 정상 표시
    }
  }

  @override
  Widget build(BuildContext context) {
    // 표시할 샘플이 하나도 없으면 섹션 숨김
    final selectedRefs = _groups
        .where((g) => g.category == _selected)
        .expand((g) => g.refs)
        .where((r) => _rows.containsKey(r.slug))
        .toList();
    if (_selected == null || selectedRefs.isEmpty) {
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
          '나만의 스타일로, 직접 만들기 or AI로 바로 만들기 — 예시 이미지',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kText),
        ),
        const SizedBox(height: 10),
        // 테마 칩 — 가로 스크롤
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _groups.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final g = _groups[i];
              final active = g.category == _selected;
              return InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: () => setState(() => _selected = g.category),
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
                    g.category,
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
        const SizedBox(height: 12),
        // 샘플 카드 — 카테고리당 최대 2장(실사/AI) 나란히, 1장이면 전체 폭
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < selectedRefs.length && i < 2; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _SampleCard(
                  ref: selectedRefs[i],
                  row: _rows[selectedRefs[i].slug]!,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          '※ 샘플 이미지는 예시입니다 · 내 사진 업로드, Pixabay 검색, AI 생성 지원',
          style: TextStyle(fontSize: 10.5, height: 1.4, color: kSubText),
        ),
      ],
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
    final isAi = ref.kind == 'ai';
    final imageUrl = row['place_image_url'] as String? ?? '';
    final badge = isAi ? '✨ AI 일러스트' : '✍️ 직접 만든 당신만의 초대장';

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
                          fontSize: 10.5,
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
