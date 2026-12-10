import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 카테고리 피커 — 선택된 카테고리 1개만 표시하는 버튼 + 탭하면
/// 전체 카테고리 그리드를 바텀시트로 보여준다. 상시 공간을 ~100px → ~50px로 절약.
/// 시트 안에서는 CategoryChipGrid(3컬럼 가로 스크롤 + 확대 미리보기)를 그대로 사용.
class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kCard,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(context),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: kLine),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: kInk,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                '변경',
                style: TextStyle(fontSize: 12, color: kSubText),
              ),
              const Icon(Icons.unfold_more, size: 18, color: kSubText),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        // 시트가 상태바(시스템 상단 메뉴) 영역까지 올라가지 않도록 높이 제한
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '어떤 모임인가요?',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('닫기', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              CategoryChipGrid(
                categories: categories,
                selected: selected,
                onSelected: (c) {
                  onSelected(c);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

/// 카테고리 칩 그리드 — 웹 create-wizard/ai-studio와 동일 배치:
/// 3개 세로 컬럼(i % 3 분배). 칩 너비는 컬럼 균등 분할이라
/// 좁은 화면에서도 가로 스크롤 없이 3컬럼이 한 화면에 들어온다.
/// 칩 탭 시 화면 중앙에 확대 미리보기를 잠시 표시한다.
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
    // 컬럼당 최대 행 수 = ceil(n/3) — 칩+간격 32px/행
    final rows = (categories.length / 3).ceil();
    return SizedBox(
      height: rows * 32.0,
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
                            onTap: () {
                              // 탭한 카테고리는 선택 상태가 되므로 노란색으로 표시
                              _showCategoryPeek(context, categories[i]);
                              onSelected(categories[i]);
                            },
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

  /// 탭한 카테고리 칩을 화면 중앙에 확대 표시했다가 자동으로 사라진다.
  static void _showCategoryPeek(BuildContext context, String label) {
    final overlay = Overlay.of(context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _CategoryPeek(label: label, onDone: () => entry.remove()),
    );
    overlay.insert(entry);
  }
}

/// 확대 미리보기 — 0.8초 동안 커졌다가 페이드아웃
class _CategoryPeek extends StatefulWidget {
  const _CategoryPeek({required this.label, required this.onDone});

  final String label;
  final VoidCallback onDone;

  @override
  State<_CategoryPeek> createState() => _CategoryPeekState();
}

class _CategoryPeekState extends State<_CategoryPeek>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward().then((_) => widget.onDone());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          // 0~25%: 0.6→1.35 확대, 25~75%: 유지, 75~100%: 페이드아웃
          final scale = t < 0.25 ? 0.6 + (t / 0.25) * 0.75 : 1.35;
          final opacity = t < 0.75 ? 1.0 : 1 - (t - 0.75) / 0.25;
          return Stack(
            children: [
              Positioned.fill(
                child: Container(color: Colors.black.withValues(alpha: 0.25)),
              ),
              Center(
                child: Opacity(
                  opacity: opacity.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: scale,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: kYellow,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: kYellowDark, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Text(
                        widget.label,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: kInk,
                        ),
                      ),
                    ),
                  ),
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
