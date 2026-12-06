import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'privacy_screen.dart';

/// 홈 화면 — 99.Template/11.홈화면 + 12.홈화면2 시안 기반 글래스 카드 디자인
/// AI 히어로 카드 / 직접 만들기·보관함 2분할 카드 / E2EE 보안 배너
/// 카드 탭 → onOpenMenu(1:만들기, 2:AI, 3:목록)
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
    with TickerProviderStateMixin {
  /// AI 히어로 카드 배경 그라데이션 순환 애니메이션
  late final AnimationController _gradient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat(reverse: true);

  /// 카드 부유/기울기 애니메이션
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _gradient.dispose();
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopHeader(),
              const SizedBox(height: 18),
              // AI 히어로 카드 — 탭 시 AI 화면
              _buildAiHeroCard(),
              const SizedBox(height: 14),
              // 하단 2분할 — 직접 만들기 & 보관함 목록
              Row(
                children: [
                  Expanded(child: _buildCreateCard()),
                  const SizedBox(width: 14),
                  Expanded(child: _buildListCard()),
                ],
              ),
              const SizedBox(height: 18),
              _buildSecurityGlassBanner(),
              const SizedBox(height: 18),
              // 개인정보/저작권 안내 진입 — REQ-035 ⑧
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrivacyScreen()),
                  ),
                  child: const Text(
                    '[안심모바일초대장] 개인정보 보호 및 저작권 안내',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 상단 인사말 & 브랜드 타이틀 + E2EE 배지
  Widget _buildTopHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            const Text(
              '반가워요 👋 ',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Color(0xFF4E5968),
              ),
            ),
            ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFFEC4899)],
              ).createShader(bounds),
              child: const Text(
                '초대합니다',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF6366F1).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: Color(0xFF6366F1),
              ),
              SizedBox(width: 4),
              Text(
                'E2EE 암호화',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6366F1),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 상단 대형 AI 카드 — 그라데이션 순환 + 3D 오브 부유
  Widget _buildAiHeroCard() {
    return AnimatedBuilder(
      animation: Listenable.merge([_gradient, _float]),
      builder: (context, child) {
        final alignShift = _gradient.value * 0.6;
        final floatY = math.sin(_float.value * math.pi) * 6;
        return _PressableGlassCard(
          onTap: () => widget.onOpenMenu?.call(2),
          gradient: LinearGradient(
            begin: Alignment(-1.0 + alignShift, -1.0),
            end: Alignment(1.0, 1.0 - alignShift),
            colors: const [
              Color(0xFF5B4FE9),
              Color(0xFF8B5CF6),
              Color(0xFF38BDF8),
            ],
          ),
          shadowColor: const Color(0xFF6366F1).withValues(alpha: 0.32),
          padding: const EdgeInsets.all(22),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -6,
                top: 4 + floatY,
                child: _build3dOrbGraphic(),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Text(
                      '✨ AI 스마트 추천',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'AI로 바로 만들기',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '문구와 디자인을 한 번에 추천받아요',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Text(
                      '오프라인 모임의 첫 시작,\n아름다운 초대장을 만들어 보세요',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  /// 하단 좌측: 직접 만들기 카드
  Widget _buildCreateCard() {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final floatY = math.cos(_float.value * math.pi) * 5;
        return _PressableGlassCard(
          height: 175,
          onTap: () => widget.onOpenMenu?.call(1),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFF8A7A), Color(0xFFFF6B95)],
          ),
          shadowColor: const Color(0xFFFF758C).withValues(alpha: 0.28),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '직접 만들기',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '나만의 스타일로',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: Transform.translate(
                  offset: Offset(0, floatY),
                  child: _build3dEnvelopeGraphic(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 하단 우측: 보관함 목록 카드
  Widget _buildListCard() {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final tiltAngle = math.sin(_float.value * math.pi) * 0.06;
        return _PressableGlassCard(
          height: 175,
          onTap: () => widget.onOpenMenu?.call(3),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4FACFE), Color(0xFF667EEA)],
          ),
          shadowColor: const Color(0xFF5B86E5).withValues(alpha: 0.28),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '보관함 목록',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '만든 카드 보기',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: Transform.rotate(
                  angle: tiltAngle,
                  child: _build3dCardStackGraphic(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 하단 공유 & E2EE 보안 안내 글래스 배너
  Widget _buildSecurityGlassBanner() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.95),
            const Color(0xFFF1F5FF).withValues(alpha: 0.9),
          ],
        ),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFEEF2FF), Color(0xFFE0E7FF)],
              ),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              color: Color(0xFF4F46E5),
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '소중한 내 사진',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  '카카오톡으로 간편하게 공유하세요.\nE2EE 기술로 서버관리자도 볼 수 없어요.\n안전하게 보호됩니다.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 3D 유리 구슬 오브젝트 (AI 카드용)
  Widget _build3dOrbGraphic() {
    return Container(
      width: 74,
      height: 74,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: [
            Colors.white.withValues(alpha: 0.85),
            const Color(0xFFA5F3FC).withValues(alpha: 0.55),
            const Color(0xFFC084FC).withValues(alpha: 0.3),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.75),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
            blurRadius: 16,
          ),
        ],
      ),
      child: const Center(
        child: Icon(Icons.auto_awesome, color: Colors.white, size: 32),
      ),
    );
  }

  /// 3D 반투명 봉투 오브젝트 (직접 만들기용)
  Widget _build3dEnvelopeGraphic() {
    return Container(
      width: 62,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.65),
            Colors.white.withValues(alpha: 0.25),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.8),
          width: 1.5,
        ),
      ),
      child: const Icon(Icons.mail_outline_rounded, color: Colors.white, size: 30),
    );
  }

  /// 3D 겹쳐진 카드 스택 오브젝트 (보관함 목록용)
  Widget _build3dCardStackGraphic() {
    return SizedBox(
      width: 68,
      height: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: 2,
            top: 2,
            child: Transform.rotate(
              angle: 0.16,
              child: _glassMiniLayer(0.25),
            ),
          ),
          Positioned(
            right: 8,
            top: 6,
            child: Transform.rotate(
              angle: 0.08,
              child: _glassMiniLayer(0.45),
            ),
          ),
          Positioned(
            right: 14,
            top: 10,
            child: _glassMiniLayer(0.75, hasIcon: true),
          ),
        ],
      ),
    );
  }

  Widget _glassMiniLayer(double opacity, {bool hasIcon = false}) {
    return Container(
      width: 46,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        color: Colors.white.withValues(alpha: opacity * 0.6),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.2,
        ),
      ),
      child: hasIcon
          ? const Icon(Icons.layers_rounded, color: Colors.white, size: 22)
          : null,
    );
  }
}

/// 터치 시 스프링처럼 살짝 눌리는 입체 글래스 카드 위젯
class _PressableGlassCard extends StatefulWidget {
  const _PressableGlassCard({
    required this.child,
    required this.gradient,
    required this.shadowColor,
    required this.padding,
    required this.onTap,
    this.height,
  });

  final Widget child;
  final Gradient gradient;
  final Color shadowColor;
  final EdgeInsetsGeometry padding;
  final double? height;
  final VoidCallback onTap;

  @override
  State<_PressableGlassCard> createState() => _PressableGlassCardState();
}

class _PressableGlassCardState extends State<_PressableGlassCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: widget.gradient,
            boxShadow: [
              BoxShadow(
                color: widget.shadowColor,
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Container(
              padding: widget.padding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                // 유리 질감 하이라이트 테두리
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.55),
                  width: 1.5,
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.22),
                    Colors.white.withValues(alpha: 0.03),
                  ],
                ),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
