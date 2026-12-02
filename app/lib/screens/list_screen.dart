import 'dart:async';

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
  List<Map<String, dynamic>> _invitations = [];
  List<Map<String, dynamic>> _recommended = [];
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

      // 추천 모임 — 내가 응답한 이름과 함께 참석한 멤버가 있는 초대장
      final names = await getRespondedNames();
      var recommended = <Map<String, dynamic>>[];
      if (names.isNotEmpty) {
        final matched = await client
            .from('response')
            .select('invitation_id,guest_name')
            .eq('status', 'attend')
            .inFilter('guest_name', names);
        final byInv = <String, Set<String>>{};
        for (final r in matched as List) {
          final iid = r['invitation_id'] as String;
          (byInv[iid] ??= <String>{}).add(r['guest_name'] as String);
        }
        if (byInv.isNotEmpty) {
          final recData = await client
              .from('invitation')
              .select(
                'id,slug,title,event_at,place_name,capacity,place_image_url,rec_count,created_at',
              )
              .inFilter('id', byInv.keys.toList())
              .order('created_at', ascending: false)
              .limit(20);
          recommended = List<Map<String, dynamic>>.from(recData as List)
            ..sort((a, b) {
              final ma = (byInv[a['id']] as Set?)?.length ?? 0;
              final mb = (byInv[b['id']] as Set?)?.length ?? 0;
              if (ma != mb) return mb.compareTo(ma);
              return (b['created_at'] as String? ?? '').compareTo(
                a['created_at'] as String? ?? '',
              );
            });
          recommended = recommended.take(5).toList();
          // 추천 노출 카운트 증가 (실패해도 목록 표시는 진행)
          final ids = recommended.map((e) => e['id'] as String).toList();
          if (ids.isNotEmpty) {
            unawaited(
              client
                  .rpc('bump_rec_count', params: {'p_ids': ids})
                  .then((_) {}, onError: (_) {}),
            );
          }
        }
      }

      if (mounted) {
        setState(() {
          _invitations = invitations;
          _recommended = recommended;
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
    // 상세 화면에서 돌아오면 참석자 수 갱신
    _loadInvitations();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // "초대장 목록" 작은 탭 — 화면 최상단 고정 (상태바 아래, 목록과 여백 없이 밀착)
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: kCard,
                border: Border.all(color: const Color(0xFFE5E0D8)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: kYellow.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '초대장 목록',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: kInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_invitations.length}',
                    style: const TextStyle(fontSize: 12, color: kSubText),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: kYellow,
            onRefresh: _loadInvitations,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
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
                // 추천 모임 — 함께한 멤버가 있는 초대장 (최대 5건)
                if (_recommended.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        const Text('🍞', style: TextStyle(fontSize: 18)),
                        const SizedBox(width: 6),
                        const Text(
                          '추천 모임',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: kText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '내가 응답한 이름과 함께한 멤버 기준',
                          style: TextStyle(fontSize: 11, color: kSubText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final r in _recommended)
                    _RecommendedCard(
                      invitation: r,
                      onTap: () => _open((r['slug'] ?? r['id']) as String),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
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

/// 추천 모임 카드 — 빵 아이콘 + 추천 회수 표시
class _RecommendedCard extends StatelessWidget {
  const _RecommendedCard({required this.invitation, required this.onTap});

  final Map<String, dynamic> invitation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final recCount = invitation['rec_count'] as int? ?? 0;
    final subtitle = [
      formatEventAt(invitation['event_at'] as String?),
      invitation['place_name'] as String? ?? '',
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
              // 빵 아이콘 (추천 표시)
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: kYellow.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: Text('🍞', style: TextStyle(fontSize: 20)),
                ),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: kSubText),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '추천 $recCount회',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.blue.shade700,
                      ),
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
}
