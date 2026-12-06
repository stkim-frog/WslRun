import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'privacy_screen.dart';

// Warm Wood & Beige 팔레트 (v46)
const _kBgWarm = Color(0xFFF5EFE2);
const _kSubWarm = Color(0xFF8C7B66);

/// 홈 탭 — Apple Invites 스타일 다크 메인 화면 (05_Reference/초대장 메인화면)
/// 폐쇄형 전환 — 공개 "다가오는 모임" 섹션 삭제, 히어로+캐러셀만 표시 (REQ-035)
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.refreshTick = 0, this.onOpenMenu});

  /// 값이 바뀌면 다가오는 모임을 다시 로드
  final int refreshTick;

  /// 카드 메뉴 탭 콜백 — 1: 만들기 / 2: AI / 3: 목록
  final void Function(int)? onOpenMenu;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  /// 카드 물결 애니메이션 — 3개 카드가 시차를 두고 위아래로 떠다님
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 히어로 / 카드 메뉴 / 안내 링크 3개 섹션을 spaceBetween으로 분산 —
    // 콘텐츠가 화면보다 작으면 빈 공간이 균등하게 벌어지고, 크면 스크롤됨
    final hero = Column(
      children: [
        const SizedBox(height: 40),
        Text(
          '오프라인 모임의 첫 시작,\n아름다운 초대장을 만들어 보세요',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.35,
            color: kInk,
          ),
        ),
        const SizedBox(height: 28),
        Padding(
          padding: const EdgeInsets.only(left: 15),
          child: Text(
            '🖼️ 소중한 내 사진,\n💬 카카오톡으로 간편하게 공유하세요.\n🔐 [E2EE] 기술로 서버관리자도 볼수 없어요.\n🛡️ 안전하게 보호됩니다.',
            textAlign: TextAlign.left,
            style: TextStyle(fontSize: 13, height: 1.8, color: _kSubWarm),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '무단 캡처·도용을 막아주는 자동 워터마크를 지원합니다',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, height: 1.6, color: _kSubWarm),
        ),
      ],
    );

    final footer = Column(
      children: [
        const SizedBox(height: 8),
        // 개인정보/저작권 안내 진입 — REQ-035 ⑧
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
            child: const Text(
              '[안심모바일초대장] 개인정보 보호 및 저작권 안내',
              style: TextStyle(fontSize: 12, color: _kSubWarm),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );

    return Scaffold(
      backgroundColor: _kBgWarm,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 40,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    hero,
                    // ── 기능 카드 메뉴 — 세로 배치, 그라데이션+플로팅 ──
                    Column(
                      children: [
                        _menuCard(
                          '📝',
                          '만들기',
                          1,
                          const [Color(0xFFFFD54F), Color(0xFFFF8F00)],
                          0.0,
                        ),
                        const SizedBox(height: 14),
                        _menuCard(
                          '✨',
                          'AI',
                          2,
                          const [Color(0xFF7E7CF4), Color(0xFF5B4FE9)],
                          0.18,
                        ),
                        const SizedBox(height: 14),
                        _menuCard(
                          '📋',
                          '목록',
                          3,
                          const [Color(0xFF26C6A0), Color(0xFF00897B)],
                          0.36,
                        ),
                      ],
                    ),
                    footer,
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 홈 메뉴 카드 — 그라데이션 배경 + 입체 그림자 + 위아래 플로팅 애니메이션.
  /// [phase] 0.0~1.0: 카드별 시차 (클수록 늦게 움직임)
  Widget _menuCard(
    String emoji,
    String label,
    int index,
    List<Color> gradient,
    double phase,
  ) {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        // 시차 적용 — 각 카드가 전체 주기에서 서로 다른 위상으로 사인파 부유
        final t = ((_float.value - phase) % 1.0 + 1.0) % 1.0;
        final dy = 5 * math.sin(2 * math.pi * t);
        return Transform.translate(
          offset: Offset(0, dy),
          child: child,
        );
      },
      child: InkWell(
        onTap: () => widget.onOpenMenu?.call(index),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          height: 84,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradient,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            boxShadow: [
              // 입체감 — 아래쪽 진한 그림자 + 부드러운 확산 그림자
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 7),
              ),
              BoxShadow(
                color: gradient.last.withValues(alpha: 0.45),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 14),
              Text(
                label,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  shadows: const [
                    Shadow(color: Colors.black26, blurRadius: 4),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
