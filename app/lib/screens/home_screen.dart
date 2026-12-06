import 'package:flutter/material.dart';

import '../theme.dart';
import 'privacy_screen.dart';

// Warm Wood & Beige 팔레트 (v46)
const _kBgWarm = Color(0xFFF5EFE2);
const _kSubWarm = Color(0xFF8C7B66);
const _kDotOffWarm = Color(0xFFD8C9B2);

/// 홈 탭 — Apple Invites 스타일 다크 메인 화면 (05_Reference/초대장 메인화면)
/// 폐쇄형 전환 — 공개 "다가오는 모임" 섹션 삭제, 히어로+캐러셀만 표시 (REQ-035)
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.refreshTick = 0, this.onOpenMenu});

  /// 값이 바뀌면 다가오는 모임을 다시 로드
  final int refreshTick;

  /// 카드 메뉴 탭 콜백 — 1: 만들기 / 2: AI / 3: 목록
  final void Function(int)? onOpenMenu;

  @override
  Widget build(BuildContext context) {
    // 히어로 / 캐러셀 / 안내 링크 3개 섹션을 spaceBetween으로 분산 —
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
                    // ── 기능 카드 메뉴 — 만들기 / AI / 목록 ──
                    Row(
                      children: [
                        _menuCard('📝', '만들기', 1),
                        const SizedBox(width: 12),
                        _menuCard('✨', 'AI', 2),
                        const SizedBox(width: 12),
                        _menuCard('📋', '목록', 3),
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

  /// 홈 메뉴 카드 — 이모지 + 라벨, 탭하면 onOpenMenu(index) 호출
  Widget _menuCard(String emoji, String label, int index) {
    return Expanded(
      child: InkWell(
        onTap: () => onOpenMenu?.call(index),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 92,
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kDotOffWarm),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
