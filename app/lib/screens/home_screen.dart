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
  const HomeScreen({super.key, this.refreshTick = 0});

  /// 값이 바뀌면 다가오는 모임을 다시 로드
  final int refreshTick;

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
          padding: const EdgeInsets.only(left: 30),
          child: Text(
            '🖼️ 소중한 내 사진,\n💬 카카오톡으로 간편하게 공유하세요.\n🔐 [종단간 암호화 - E2EE] 기술로 서버관리자도 볼수 없어요.\n🛡️ 안전하게 보호됩니다.',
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
                    // ── 샘플 초대장 이미지 캐러셀 — 좌우 스와이프로 전환 ──
                    const _SampleCarousel(),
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
}

/// 샘플 초대장 이미지 캐러셀 — 좌우 스와이프로 전환 + 페이지 인디케이터
class _SampleCarousel extends StatefulWidget {
  const _SampleCarousel();

  static const _images = [
    'assets/samples/sample_1.webp',
    'assets/samples/sample_2.webp',
    'assets/samples/sample_3.webp',
    'assets/samples/sample_4.webp',
    'assets/samples/sample_5.webp',
    'assets/samples/sample_6.webp',
  ];

  @override
  State<_SampleCarousel> createState() => _SampleCarouselState();
}

class _SampleCarouselState extends State<_SampleCarousel> {
  final _controller = PageController(viewportFraction: 1.0);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 카드 너비의 1:3 비율 — 세로 길이 절반 (viewportFraction 1.0 — 좌우 이웃 노출 없음)
        final cardWidth = constraints.maxWidth - 12;
        final height = cardWidth / 3;
        return Column(
          children: [
            SizedBox(
              height: height,
              child: PageView.builder(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                itemCount: _SampleCarousel._images.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      _SampleCarousel._images[i],
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _SampleCarousel._images.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _page == i ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _page == i ? kInk : _kDotOffWarm,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
