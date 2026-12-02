import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../util.dart';
import 'detail_screen.dart';

/// 홈 탭 — Apple Invites 스타일 다크 메인 화면 (05_Reference/초대장 메인화면)
/// 히어로(브랜드+태그라인) + 샘플 초대장 이미지 캐러셀 + 다가오는 모임 카드
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.refreshTick = 0});

  /// 값이 바뀌면 다가오는 모임을 다시 로드
  final int refreshTick;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _bg = Color(0xFF191009);

  List<Map<String, dynamic>> _upcoming = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadUpcoming();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick) {
      _loadUpcoming();
    }
  }

  Future<void> _loadUpcoming() async {
    try {
      final data = await Supabase.instance.client
          .from('invitation')
          .select(
            'id,slug,title,event_at,place_name,capacity,place_image_url,share_count',
          )
          .gte('event_at', DateTime.now().toUtc().toIso8601String())
          .order('event_at', ascending: true)
          .limit(5);
      if (mounted) {
        setState(() {
          _upcoming = List<Map<String, dynamic>>.from(data as List);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String ref) async {
    if (ref.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvitationDetailScreen(invitationId: ref),
      ),
    );
    _loadUpcoming();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: kYellow,
          onRefresh: _loadUpcoming,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
            children: [
              // ── 히어로 — Apple Invites 스타일 중앙 정렬 ──
              const SizedBox(height: 24),
              const Text(
                'SLOWRUN',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 6,
                  color: kYellow,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                '초대장',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '오프라인 모임의 첫 시작,\n아름다운 초대장을 만들어 보세요',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '누구나 초대장을 만들 수 있고,\n카카오톡으로 간편하게 공유할 수 있습니다.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 36),
              // ── 샘플 초대장 이미지 캐러셀 — 좌우 스와이프로 전환 ──
              const _SampleCarousel(),
              // ── 다가오는 모임 ──
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: CircularProgressIndicator(color: kYellow),
                  ),
                )
              else if (_upcoming.isNotEmpty) ...[
                const SizedBox(height: 40),
                Row(
                  children: [
                    Text(
                      '다가오는 모임',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_upcoming.length}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final inv in _upcoming)
                  _UpcomingCard(
                    invitation: inv,
                    onTap: () => _open((inv['slug'] ?? inv['id']) as String),
                  ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// 다가오는 모임 카드 — 다크 카드 + D-day 표시
class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.invitation, required this.onTap});

  final Map<String, dynamic> invitation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final imageUrl = invitation['place_image_url'] as String?;
    final days = daysUntil(invitation['event_at'] as String?);
    final capacity = invitation['capacity'];
    final subtitle = [
      formatEventAt(invitation['event_at'] as String?),
      invitation['place_name'] as String? ?? '',
      if (capacity != null) '정원 $capacity석',
    ].where((s) => s.isNotEmpty).join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: imageUrl != null
                      ? Image.network(
                          imageUrl,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _placeholder(),
                        )
                      : _placeholder(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              invitation['title'] as String? ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (days >= 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: kYellow.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                days == 0 ? 'D-day' : 'D-$days',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: kYellow,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 64,
      height: 64,
      color: Colors.white.withValues(alpha: 0.1),
      child: Icon(
        Icons.event_outlined,
        color: Colors.white.withValues(alpha: 0.4),
      ),
    );
  }
}

/// 샘플 초대장 이미지 캐러셀 — 좌우 스와이프로 전환 + 페이지 인디케이터
class _SampleCarousel extends StatefulWidget {
  const _SampleCarousel();

  static const _images = [
    'assets/samples/sample_run.png',
    'assets/samples/sample_night.png',
    'assets/samples/sample_hike.png',
  ];

  @override
  State<_SampleCarousel> createState() => _SampleCarouselState();
}

class _SampleCarouselState extends State<_SampleCarousel> {
  final _controller = PageController(viewportFraction: 0.82);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 320,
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
                  color: _page == i
                      ? kYellow
                      : Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
