import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../categories.dart';
import '../theme.dart';
import '../util.dart';

/// AI 이미지 풀 — /api/ai-image-pool 인덱스를 카테고리/화풍/이미지 매체별로
/// 필터링해 카드 그리드로 보여준다 (웹 /ai-pool과 동일 데이터).
class AiPoolScreen extends StatefulWidget {
  const AiPoolScreen({super.key});

  @override
  State<AiPoolScreen> createState() => _AiPoolScreenState();
}

class _PoolImage {
  const _PoolImage({
    required this.url,
    required this.category,
    required this.theme,
    required this.imageStyle,
    required this.quality,
    required this.phrase,
    required this.uses,
    required this.created,
  });

  final String url;
  final String category;
  final String theme;
  final String imageStyle;
  final String quality;
  final String phrase;
  final int uses;
  final int created;

  factory _PoolImage.fromJson(Map<String, dynamic> j) => _PoolImage(
    url: j['url'] as String? ?? '',
    category: j['category'] as String? ?? '',
    theme: j['theme'] as String? ?? '',
    imageStyle: j['imageStyle'] as String? ?? 'illustration',
    quality: j['quality'] as String? ?? 'free',
    phrase: j['phrase'] as String? ?? '',
    uses: (j['uses'] as num?)?.toInt() ?? 0,
    created: (j['created'] as num?)?.toInt() ?? 0,
  );
}

class _AiPoolScreenState extends State<AiPoolScreen> {
  // ai_image_screen의 카테고리/화풍과 동일 — 이모지 제거 키 → 라벨
  static const _categoryLabels = {
    '크리스마스': '🎄 크리스마스',
    '팀 회식': '🍻 팀 회식',
    '연말 파티': '🥂 연말 파티',
    '생일 축하': '🎂 생일 축하',
    '동호회 모임': '🏃 동호회 모임',
    '소풍/피크닉': '🍱 소풍/피크닉',
    '캠핑': '⛺ 캠핑',
    '등산/트레킹': '🥾 등산/트레킹',
    '영화 감상': '🎬 영화 감상',
    '보드게임': '🎲 보드게임',
    '브런치/카페': '☕ 브런치/카페',
    '운동/스포츠': '⚽ 운동/스포츠',
    '전시회/공연': '🎨 전시회/공연',
    '당일치기': '🏖️ 당일치기',
    '여행': '🧳 여행',
    '독서모임': '📚 독서모임',
    '결혼식/청첩장': '💍 결혼식/청첩장',
    '돌잔치/회혼잔치': '👶 돌잔치/회혼잔치',
    '입학/졸업식': '🎓 입학/졸업식',
    '개업/기념식': '🎊 개업/기념식',
    '기념일 파티': '💐 기념일 파티',
    '기타': '✨ 기타',
  };
  static const _themeLabels = {
    'warm': '따뜻한 일러스트',
    'minimal': '미니멀 플랫',
    'dreamy': '감성 수채화',
    'modern': '모던 지오메트릭',
    'festive': '화려한 축제',
    'vintage': '빈티지 포스터',
    'japanese': '일본풍 일러스트',
    'oil': '유화풍',
    'line': '라인 아트',
    'cute': '귀여운 캐릭터',
    'neon': '네온 사이버',
    'clay': '클레이 공예',
    'pixel': '픽셀 아트',
    'sketch': '연필 스케치',
    'pop': '팝아트',
    'blueprint': '블루프린트',
    'webtoon': '만화풍',
    'render3d': '3D 일러스트',
    'papercut': '페이퍼컷',
    'chalk': '칠판 아트',
  };
  static const _imageStyleLabels = {
    'illustration': '🎨 일러스트',
    'photo': '📷 실사',
  };
  static const _qualityLabels = {
    'paid': '💎 유료',
    'pixabay': '📷 Pixabay',
  };

  /// 카테고리 필터 칩 — 월별 부스트 반영 순서 (categories.dart orderedCategories)
  List<MapEntry<String, String>> _orderedCategoryEntries() {
    final order = orderedCategories();
    int rank(MapEntry<String, String> e) {
      final i = order.indexOf(e.value);
      return i == -1 ? 1 << 30 : i;
    }

    return _categoryLabels.entries.toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  List<_PoolImage> _images = [];
  bool _loading = true;
  String _category = 'all';
  String _imageStyle = 'all';
  String _theme = 'all';
  String _source = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await http.get(Uri.parse('$siteUrl/api/ai-image-pool'));
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        final list = (j['images'] as List? ?? const [])
            .map((e) => _PoolImage.fromJson(Map<String, dynamic>.from(e as Map)))
            .where((e) => e.url.isNotEmpty)
            .toList();
        if (mounted) setState(() => _images = list);
      }
    } catch (_) {
      // 조회 실패 시 빈 목록
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_PoolImage> get _filtered => _images
      .where(
        (i) =>
            (_source == 'all' ||
                (_source == 'pixabay') == (i.quality == 'pixabay')) &&
            (_category == 'all' || i.category == _category) &&
            (_imageStyle == 'all' || i.imageStyle == _imageStyle) &&
            (_theme == 'all' || i.theme == _theme),
      )
      .toList();

  /// 필터에 등장하는 화풍만 노출 (실제 풀에 있는 테마)
  List<String> get _themes {
    final set = _images.map((i) => i.theme).where((t) => t.isNotEmpty).toSet();
    return _themeLabels.keys.where(set.contains).toList();
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? kYellow.withValues(alpha: 0.2) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? kYellowDark : kLine,
            width: active ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            color: active ? kInk : kText,
          ),
        ),
      ),
    );
  }

  Widget _chipRow(List<Widget> children) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        title: const Text(
          '🖼️ AI 이미지 풀',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          // 출처 필터
          _chipRow([
            _chip('전체', _source == 'all', () => setState(() => _source = 'all')),
            _chip('✨ AI 생성', _source == 'ai',
                () => setState(() => _source = 'ai')),
            _chip('📷 Pixabay', _source == 'pixabay',
                () => setState(() => _source = 'pixabay')),
          ]),
          const SizedBox(height: 8),
          // 카테고리 필터
          _chipRow([
            _chip('전체모임', _category == 'all', () => setState(() => _category = 'all')),
            // 칩 순서 — 월별 부스트 반영 카테고리 순서 (categories.dart)
            ..._orderedCategoryEntries().map(
              (e) => _chip(
                e.value,
                _category == e.key,
                () => setState(
                  () => _category = _category == e.key ? 'all' : e.key,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          // 이미지 매체 필터
          _chipRow([
            _chip('전체 스타일', _imageStyle == 'all',
                () => setState(() => _imageStyle = 'all')),
            ..._imageStyleLabels.entries.map(
              (e) => _chip(
                e.value,
                _imageStyle == e.key,
                () => setState(
                  () => _imageStyle = _imageStyle == e.key ? 'all' : e.key,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          // 화풍 필터 — 풀에 실제 존재하는 테마만
          if (_themes.length > 1)
            _chipRow([
              _chip('전체 화풍', _theme == 'all', () => setState(() => _theme = 'all')),
              ..._themes.map(
                (t) => _chip(
                  _themeLabels[t] ?? t,
                  _theme == t,
                  () => setState(() => _theme = _theme == t ? 'all' : t),
                ),
              ),
            ]),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? Center(
                    child: Text(
                      _images.isEmpty
                          ? '아직 모인 AI 이미지가 없어요.\nAI 감성 초대장에서 이미지를 생성해보세요!'
                          : '조건에 맞는 이미지가 없어요.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: kSubText, fontSize: 13),
                    ),
                  )
                : GridView.builder(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      20 + MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.62,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final img = filtered[i];
                      final catLabel =
                          _categoryLabels[img.category] ?? img.category;
                      final themeLabel =
                          _themeLabels[img.theme] ?? img.theme;
                      final styleLabel =
                          _imageStyleLabels[img.imageStyle] ?? img.imageStyle;
                      final qualityLabel = _qualityLabels[img.quality];
                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: kLine),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Image.network(
                                img.url,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: kLine,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                    color: kSubText,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          catLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: kInk,
                                          ),
                                        ),
                                      ),
                                      if (qualityLabel != null) ...[
                                        const SizedBox(width: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(
                                              0xFFEFF6FF,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            qualityLabel,
                                            style: const TextStyle(
                                              fontSize: 8,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF2563EB),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(width: 4),
                                      Text(
                                        styleLabel,
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          color: kSubText,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    '${img.theme.isNotEmpty ? themeLabel : (img.phrase.isNotEmpty ? img.phrase : 'Pixabay 사진')}${img.uses > 1 ? ' · ${img.uses}회 사용' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: kSubText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
