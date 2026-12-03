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
    return Scaffold(
      backgroundColor: _kBgWarm,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
          children: [
              // ── 히어로 — Apple Invites 스타일 중앙 정렬 ──
              const SizedBox(height: 24),
              const Text(
                '안심 모바일 초대장',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 56),
              Text(
                '오프라인 모임의 첫 시작,\n아름다운 초대장을 만들어 보세요',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  height: 1.35,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '누구나 초대장을 만들 수 있고,\n카카오톡으로 간편하게 공유할 수 있습니다.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.6, color: _kSubWarm),
              ),
              const SizedBox(height: 36),
              // ── 샘플 초대장 이미지 캐러셀 — 좌우 스와이프로 전환 ──
              const _SampleCarousel(),
              const SizedBox(height: 24),
              // 개인정보/저작권 안내 진입 — REQ-035 ⑧
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PrivacyScreen(),
                    ),
                  ),
                  child: const Text(
                    '개인정보 및 저작권 안내',
                    style: TextStyle(fontSize: 12, color: _kSubWarm),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
    );
  }
}

/// 샘플 초대장 이미지 캐러셀 — 좌우 스와이프로 전환 + 페이지 인디케이터
class _SampleCarousel extends StatefulWidget {
  const _SampleCarousel();

  static const _images = [
    'assets/samples/sample_1.png',
    'assets/samples/sample_2.png',
    'assets/samples/sample_3.png',
    'assets/samples/sample_4.png',
    'assets/samples/sample_5.png',
  ];

  @override
  State<_SampleCarousel> createState() => _SampleCarouselState();
}

class _SampleCarouselState extends State<_SampleCarousel> {
  final _controller = PageController(viewportFraction: 0.88);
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
        // 카드 너비의 4:3 비율
        final cardWidth = constraints.maxWidth * 0.88 - 12;
        final height = cardWidth * 4 / 3;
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
