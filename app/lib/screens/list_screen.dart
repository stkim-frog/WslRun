import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../util.dart';
import 'detail_screen.dart';

/// 초대장 리스트 탭 — 코드 입력 + DB 초대장 카드 목록 (05_App_UX_Design §3.2)
class InvitationListScreen extends StatefulWidget {
  const InvitationListScreen({super.key, this.refreshTick = 0});

  /// 값이 바뀌면 목록을 다시 로드 (탭 전환/생성 후 복귀 대응)
  final int refreshTick;

  @override
  State<InvitationListScreen> createState() => _InvitationListScreenState();
}

class _InvitationListScreenState extends State<InvitationListScreen> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _invitations = [];
  Map<String, int> _attendeeCounts = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadInvitations();
  }

  @override
  void didUpdateWidget(InvitationListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick) {
      _loadInvitations();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadInvitations() async {
    try {
      final client = Supabase.instance.client;
      final data = await client
          .from('invitation')
          .select(
            'id,slug,title,event_at,place_name,capacity,place_image_url,share_count,created_at',
          )
          .order('created_at', ascending: false)
          .limit(50);
      // 정렬: 공유 수 많은 순 → 최신 생성순
      final invitations = List<Map<String, dynamic>>.from(data as List)
        ..sort((a, b) {
          final sc = ((b['share_count'] as int?) ?? 0).compareTo(
            (a['share_count'] as int?) ?? 0,
          );
          if (sc != 0) return sc;
          return (b['created_at'] as String? ?? '').compareTo(
            a['created_at'] as String? ?? '',
          );
        });
      final responses = await client
          .from('response')
          .select('invitation_id,status');
      final counts = <String, int>{};
      for (final r in responses as List) {
        if (r['status'] != 'attend') continue;
        final id = r['invitation_id'] as String;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      if (mounted) {
        setState(() {
          _invitations = invitations;
          _attendeeCounts = counts;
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
    // 상세 화면에서 돌아오면 입력값 초기화 + 참석자 수 갱신
    _controller.clear();
    _loadInvitations();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kYellow,
      onRefresh: _loadInvitations,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // 코드/링크 입력 카드
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _controller,
                  decoration: fieldDecoration(
                    '초대장 코드 또는 링크',
                    hint: '예: 양송이버섯-049 또는 공유 링크 붙여넣기',
                  ),
                  onSubmitted: (v) => _open(extractRef(v)),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: primaryButtonStyle(),
                  onPressed: () => _open(extractRef(_controller.text)),
                  child: const Text('초대장 열기'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // 섹션 헤더
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                const Text(
                  '초대장 목록',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: kText,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${_invitations.length}',
                  style: const TextStyle(fontSize: 13, color: kSubText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_invitations.isEmpty)
            AppCard(
              child: const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    '등록된 초대장이 없습니다.',
                    style: TextStyle(color: kSubText),
                  ),
                ),
              ),
            )
          else
            for (final inv in _invitations)
              _InvitationCard(
                invitation: inv,
                attendeeCount: _attendeeCounts[inv['id']] ?? 0,
                onTap: () => _open((inv['slug'] ?? inv['id']) as String),
              ),
        ],
      ),
    );
  }
}

/// 초대장 카드 — 썸네일 + 제목 + 부제
class _InvitationCard extends StatelessWidget {
  const _InvitationCard({
    required this.invitation,
    required this.attendeeCount,
    required this.onTap,
  });

  final Map<String, dynamic> invitation;
  final int attendeeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final imageUrl = invitation['place_image_url'] as String?;
    final capacity = invitation['capacity'];
    final shareCount = invitation['share_count'] as int? ?? 0;
    final subtitle = [
      formatEventAt(invitation['event_at'] as String?),
      invitation['place_name'] as String? ?? '',
      '$attendeeCount/${capacity ?? '-'}/명',
      if (shareCount > 0) '공유 $shareCount',
    ].where((s) => s.isNotEmpty).join(' · ');

    return AppCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadiusCard),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // 썸네일 또는 플레이스홀더
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: imageUrl != null
                    ? Image.network(
                        imageUrl,
                        width: 56,
                        height: 56,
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
                    Text(
                      invitation['title'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: kText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: kSubText),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: kSubText),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 56,
      height: 56,
      color: kLine,
      child: const Icon(Icons.event_outlined, color: kSubText),
    );
  }
}
