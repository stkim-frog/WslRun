import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 카테고리 칩 그리드 — 웹 create-wizard/ai-studio와 동일 배치:
/// 3개 세로 컬럼(i % 3 분배). 칩 너비는 컬럼 균등 분할이라
/// 좁은 화면에서도 가로 스크롤 없이 3컬럼이 한 화면에 들어온다.
class CategoryChipGrid extends StatelessWidget {
  const CategoryChipGrid({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    this.controller,
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 3컬럼 + 컬럼 사이 8px 간격 2개 — 남는 폭을 컬럼이 균등 분할
          final colWidth = (constraints.maxWidth - 16) / 3;
          return ListView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 8),
            children: [
              for (var row = 0; row < 3; row++)
                Padding(
                  padding: EdgeInsets.only(right: row < 2 ? 8 : 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = row; i < categories.length; i += 3)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _CategoryChip(
                            label: categories[i],
                            width: colWidth,
                            selected: categories[i] == selected,
                            onTap: () => onSelected(categories[i]),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.width,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? kYellow : const Color(0xFFF0F0F2),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: selected ? kInk : const Color(0xFF52525B),
            ),
          ),
        ),
      ),
    );
  }
}
