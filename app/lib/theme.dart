import 'package:material_ui/material_ui.dart';

// ── 디자인 토큰 (M3 스케일 기준, 05_App_UX_Design.md §2) ──────
const kYellow = Color(0xFFFEE500); // 카카오 옐로우 — primary
const kYellowDark = Color(0xFFE6D600); // pressed 틴트
const kInk = Color(0xFF3C1E1E); // 카카오 브랜드 브라운
const kBg = Color(0xFFF7F7F9);
const kCard = Colors.white;
const kText = Color(0xFF1A1A1A);
const kSubText = Color(0xFF8A8A8E);
const kLine = Color(0xFFE8E8EC);
const kDanger = Color(0xFFD64545);

const kRadiusCard = 16.0;
const kRadiusField = 12.0;

/// 공통 카드 — 흰 배경 + 얇은 보더 + radius 16
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: kCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusCard),
        side: const BorderSide(color: kLine),
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.all(16),
        child: child,
      ),
    );
  }
}

/// 참조 디자인의 'ㆍ' 불릿 정보 행 — 라벨(회색) + 값(semibold)
class InfoBullet extends StatelessWidget {
  const InfoBullet({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ㆍ', style: TextStyle(fontSize: 15, color: kText)),
              const SizedBox(width: 4),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$label: ',
                        style: const TextStyle(color: kSubText),
                      ),
                      TextSpan(
                        text: value,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: onTap != null
                              ? const Color(0xFF2563EB)
                              : kText,
                          decoration: onTap != null
                              ? TextDecoration.underline
                              : null,
                          decorationColor: const Color(0xFF2563EB),
                        ),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ),
              if (onTap != null)
                const Padding(
                  padding: EdgeInsets.only(left: 4, top: 2),
                  child: Icon(
                    Icons.open_in_new,
                    size: 13,
                    color: Color(0xFF2563EB),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 상태 뱃지 — pill 형태
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// 카카오 옐로우 primary 버튼 스타일
ButtonStyle primaryButtonStyle() {
  return FilledButton.styleFrom(
    backgroundColor: kYellow,
    foregroundColor: kInk,
    disabledBackgroundColor: kLine,
    disabledForegroundColor: kSubText,
    minimumSize: const Size.fromHeight(52),
    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
    ),
  );
}

/// 보조 버튼 스타일
ButtonStyle secondaryButtonStyle() {
  return OutlinedButton.styleFrom(
    foregroundColor: kText,
    minimumSize: const Size.fromHeight(52),
    side: const BorderSide(color: kLine),
    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
    ),
  );
}

/// 통일 입력 필드 데코레이션
InputDecoration fieldDecoration(String? label, {String? hint, String? helper}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperStyle: const TextStyle(color: kSubText, fontSize: 12),
    filled: true,
    fillColor: kCard,
    // 상단 패딩을 넉넉히 — floating label이 테두리 위로 뜰 공간 확보
    // (상단이 좁으면 라벨 윗부분이 필드 안쪽으로 밀려 잘려 보임)
    contentPadding: const EdgeInsets.fromLTRB(14, 20, 14, 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kLine),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kLine),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kYellow, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kDanger),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kDanger, width: 1.5),
    ),
  );
}
