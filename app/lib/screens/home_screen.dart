import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../jazz_player.dart';
import '../sample_gallery.dart';
import '../theme.dart';
import '../util.dart';
import 'ai_pool_screen.dart';
import 'card_screen.dart';
import 'jazz_screen.dart';
import 'oneline_screen.dart';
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
  /// 카드 부유/기울기 애니메이션
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  /// AI 히어로 카드 높이 측정용 — 측정값을 하단 2개 카드 높이에 그대로 사용
  final GlobalKey _aiCardKey = GlobalKey();
  double _cardHeight = 220;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncCardHeight());
  }

  void _syncCardHeight() {
    final box = _aiCardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !mounted) return;
    final h = box.size.height;
    if ((h - _cardHeight).abs() > 0.5) {
      setState(() => _cardHeight = h);
    }
  }

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopHeader(),
              const SizedBox(height: 18),
              // 한줄초대장 히어로 — 메인 서비스, 탭 시 전용 화면
              KeyedSubtree(key: _aiCardKey, child: _buildOnelineHeroCard()),
              const SizedBox(height: 14),
              // 서브 2분할 — 감성초대장 / 정성초대장
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildAiSubCard()),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      children: [
                        _buildCreateCard(),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // 초대장목록 — 최하단 전체폭 카드
              _buildListCard(),
              const SizedBox(height: 14),
              // 테마별 샘플 초대장 갤러리 — 실사/AI 미리보기 (하단에 BGM 샘플 포함)
              const SampleGallery(),
              const SizedBox(height: 10),
              // 이미지풀 — 카테고리/화풍/스타일별 생성 이미지 모아보기
              // BGM 샘플 아래 배치
              InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AiPoolScreen()),
                ),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: kLine),
                  ),
                  child: const Row(
                    children: [
                      Text('🖼️', style: TextStyle(fontSize: 22)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '이미지풀',
                              style: TextStyle(
                                color: kInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '카테고리·화풍·스타일별 AI 생성 이미지 모아보기',
                              style: TextStyle(
                                color: kSubText,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: kSubText, size: 22),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // 재즈 연주 — 듣기 전용 100곡 (R2 jazz/ 카탈로그)
              InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const JazzScreen()),
                ),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: kLine),
                  ),
                  child: const Row(
                    children: [
                      Text('🎷', style: TextStyle(fontSize: 22)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '재즈 연주',
                              style: TextStyle(
                                color: kInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '재즈 연주를 들으면서 초대하세요.',
                              style: TextStyle(
                                color: kSubText,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: kSubText, size: 22),
                    ],
                  ),
                ),
              ),
              // 재즈 재생 중 미니 바 — 다른 화면 작업 중에도 상태 확인/제어
              ListenableBuilder(
                listenable: JazzPlayer.instance,
                builder: (context, _) => _buildJazzNowPlaying(),
              ),
              const SizedBox(height: 14),
              // 인사 카드 섹션 — 초대장과 별개의 로즈톤 카드 (웹 홈과 동일)
              _buildCardSection(),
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
                    '[Gather] 개인정보 보호 및 저작권 안내',
                    style: TextStyle(fontSize: 12, color: kSubText),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 재즈 지금 재생 중 미니 바 — 재생 중일 때만 표시, 탭 시 재즈 화면 이동
  Widget _buildJazzNowPlaying() {
    final p = JazzPlayer.instance;
    final t = p.track;
    if (t == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const JazzScreen()),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kYellow, width: 1.2),
            ),
            child: Row(
              children: [
                Icon(
                  p.playing ? Icons.equalizer : Icons.music_note,
                  color: kYellow,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: kInk,
                        ),
                      ),
                      Text(
                        '${t.artist} · ${p.playing ? '재생 중' : '일시정지'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: kSubText),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    p.playing ? Icons.pause_circle : Icons.play_circle,
                    color: kYellow,
                    size: 30,
                  ),
                  onPressed: () => p.playing ? p.pause() : p.toggle(t),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 인사 카드 섹션 — 샘플 카드 썸네일 + 만들기 버튼 (웹 홈 /card 섹션 대응)
  Widget _buildCardSection() {
    const samples = [
      ('연근-960', '감사 인사', '💐',
          'https://img.thinkthenrun.com/ai/7e712018-458c-4e51-8a49-86848cb9bfd7.jpg'),
      ('마늘쫑-878', '축하', '🎉',
          'https://img.thinkthenrun.com/ai/075681b2-0e46-4d5a-8fa4-7baadd0fdd18.jpg'),
      ('숙주-201', '작별 인사', '💌',
          'https://img.thinkthenrun.com/ai/b6c74b83-796a-48ac-8403-314e0872b41c.jpg'),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF1F2), Color(0xFFFCE7F3)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFBCFE8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text(
                '💌 인사 카드',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF9F1239),
                ),
              ),
              SizedBox(width: 8),
              Text(
                '모임 말고 마음을 전할 때',
                style: TextStyle(fontSize: 11, color: kSubText),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: samples.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final s = samples[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => launchUrl(
                    Uri.parse('$siteUrl/c/${Uri.encodeComponent(s.$1)}'),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Container(
                    width: 84,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(11),
                          ),
                          child: Image.network(
                            s.$4,
                            height: 56,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              height: 56,
                              color: const Color(0xFFFFF1F2),
                              alignment: Alignment.center,
                              child: Text(s.$3, style: const TextStyle(fontSize: 22)),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              s.$2,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: kText,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CardScreen()),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFB7185),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                '카드 만들기 →',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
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
              '반가워요 👋',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: kSubText,
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: kYellow.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: kInk,
              ),
              SizedBox(width: 4),
              Text(
                'E2EE 암호화',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: kInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 감성초대장 서브 카드 — 탭 시 AI 화면 (메인 히어로는 한줄초대장)
  Widget _buildAiSubCard() {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final floatY = math.sin(_float.value * math.pi) * 5;
        return _PressableGlassCard(
          height: _cardHeight * 0.75,
          onTap: () => widget.onOpenMenu?.call(2),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF7E57C2), Color(0xFFAB47BC), Color(0xFFEC407A)],
          ),
          shadowColor: const Color(0xFFEC407A).withValues(alpha: 0.3),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '감성초대장',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      shadows: [Shadow(color: Colors.black26, blurRadius: 4)],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'AI가 그려주는\n감성 초대장',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                      shadows: const [Shadow(color: Colors.black26, blurRadius: 4)],
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: Transform.translate(
                  offset: Offset(0, floatY),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 한줄초대장 히어로 카드 — 메인 서비스, 탭 시 전용 화면
  Widget _buildOnelineHeroCard() {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final floatY = math.sin(_float.value * math.pi) * 6;
        return _PressableGlassCard(
          height: _cardHeight,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const OnelineScreen()),
          ),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [kYellow, Color(0xFFFFB300), Color(0xFFFF8A50)],
          ),
          shadowColor: const Color(0xFFF57C00).withValues(alpha: 0.3),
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
                      color: kInk.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      '✨ AI 원클릭',
                      style: TextStyle(
                        color: kInk,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '한줄초대장',
                    style: TextStyle(
                      color: kInk,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '한 줄만 적으면 AI가 초대장을 완성해드려요',
                    style: TextStyle(
                      color: kInk.withValues(alpha: 0.75),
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
                      color: Colors.white.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    child: const Text(
                      '다음 주 토요일 저녁 강남에서\n회사 동료 10명 회식',
                      style: TextStyle(
                        color: kInk,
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
          height: _cardHeight * 0.75,
          onTap: () => widget.onOpenMenu?.call(1),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEF6C00), Color(0xFFE65100)],
          ),
          shadowColor: const Color(0xFFEF6C00).withValues(alpha: 0.3),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '정성초대장',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'AI추천 실사사진\n내사진첨부',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      height: 1.4,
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

  /// 초대장목록 카드 — 최하단 전체폭
  Widget _buildListCard() {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final tiltAngle = math.sin(_float.value * math.pi) * 0.06;
        return _PressableGlassCard(
          height: 120,
          onTap: () => widget.onOpenMenu?.call(3),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFD9A21B), Color(0xFF8F5A1D)],
          ),
          shadowColor: const Color(0xFF8F5A1D).withValues(alpha: 0.3),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '초대장목록',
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
                    SizedBox(height: 4),
                    Text(
                      '공지사항 카톡전송',
                      style: TextStyle(
                        color: Color(0xFFFDE68A),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Transform.rotate(
                angle: tiltAngle,
                child: _build3dCardStackGraphic(),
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
            const Color(0xFFFFF8E1).withValues(alpha: 0.9),
          ],
        ),
        border: Border.all(color: kLine, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: kYellowDark.withValues(alpha: 0.15),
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
                colors: [Color(0xFFFFF9C4), Color(0xFFFFF59D)],
              ),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              color: kInk,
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
                    color: kText,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  '카카오톡으로 간편하게 공유하세요.\nE2EE 기술로 서버관리자도 볼 수 없어요.\n안전하게 보호됩니다.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: kSubText,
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
            const Color(0xFFFFF3C4).withValues(alpha: 0.55),
            const Color(0xFFFFB74D).withValues(alpha: 0.3),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.75),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF9800).withValues(alpha: 0.4),
            blurRadius: 16,
          ),
        ],
      ),
      child: const Center(
        child: Icon(Icons.auto_awesome, color: kInk, size: 32),
      ),
    );
  }

  /// 3D 반투명 봉투 오브젝트 (직접 만들기용) — AI 카드 오브(74px)와 동일 스케일
  Widget _build3dEnvelopeGraphic() {
    return Container(
      width: 76,
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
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
      child: const Icon(Icons.mail_outline_rounded, color: Colors.white, size: 34),
    );
  }

  /// 3D 겹쳐진 카드 스택 오브젝트 (보관함 목록용) — AI 카드 오브(74px)와 동일 스케일
  Widget _build3dCardStackGraphic() {
    return SizedBox(
      width: 80,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: 3,
            top: 3,
            child: Transform.rotate(
              angle: 0.16,
              child: _glassMiniLayer(0.25),
            ),
          ),
          Positioned(
            right: 9,
            top: 7,
            child: Transform.rotate(
              angle: 0.08,
              child: _glassMiniLayer(0.45),
            ),
          ),
          Positioned(
            right: 15,
            top: 11,
            child: _glassMiniLayer(0.75, hasIcon: true),
          ),
        ],
      ),
    );
  }

  Widget _glassMiniLayer(double opacity, {bool hasIcon = false}) {
    return Container(
      width: 52,
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withValues(alpha: opacity * 0.6),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.2,
        ),
      ),
      child: hasIcon
          ? const Icon(Icons.layers_rounded, color: Colors.white, size: 24)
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
