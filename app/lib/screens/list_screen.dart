import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../key_backup.dart';
import '../theme.dart';
import '../util.dart';
import 'admin_screen.dart';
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
  // 폐쇄형 목록 — 기기 로컬 레지스트리의 "내가 만든/받은" 초대장만 표시 (REQ-035)
  List<InviteRegistryEntry> _entries = [];
  List<Map<String, dynamic>> _invitations = [];
  List<Map<String, dynamic>> _hiddenInvitations = [];
  Map<String, int> _attendeeCounts = {};
  Map<String, int> _noticeCounts = {};
  Map<String, String> _latestNotices = {};
  bool _loading = true;
  bool _loadFailed = false;
  // 역할 탭 — 'made'=초대한 초대장, 'received'=초대받은 초대장
  String _listTab = 'made';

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
      final entries = await getRegistry();
      _entries = entries;
      final hiddenRefs = entries
          .where((e) => e.hidden)
          .map((e) => e.ref)
          .toSet();
      if (entries.isEmpty) {
        if (mounted) {
          setState(() {
            _invitations = [];
            _hiddenInvitations = [];
            _attendeeCounts = {};
            _noticeCounts = {};
            _latestNotices = {};
            _loading = false;
            _loadFailed = false;
          });
        }
        return;
      }

      final refs = entries.map((e) => e.ref).toList();
      final uuidRefs = refs.where(uuidRe.hasMatch).toList();
      const cols =
          'id,slug,title,event_at,place_name,capacity,place_image_url,'
          'share_count,created_at,locked';
      const colsNoLock =
          'id,slug,title,event_at,place_name,capacity,place_image_url,'
          'share_count,created_at';
      Future<List<dynamic>> fetch(String selectCols) => Future.wait([
        client.from('invitation').select(selectCols).inFilter('slug', refs),
        if (uuidRefs.isNotEmpty)
          client.from('invitation').select(selectCols).inFilter('id', uuidRefs),
      ]);
      // slug 기준 + uuid 기준 병렬 조회 후 id 기준 병합
      // locked 컬럼 미적용 환경은 locked 제외로 재조회
      List<dynamic> results;
      try {
        results = await fetch(cols);
      } catch (_) {
        results = await fetch(colsNoLock);
      }
      var rows = <Map<String, dynamic>>[];
      for (final r in results) {
        rows.addAll(List<Map<String, dynamic>>.from(r as List));
      }

      // 레지스트리에 있지만 서버에 없는 항목(삭제됨)은 레지스트리에서 정리
      final foundRefs = rows
          .map((r) => (r['slug'] ?? r['id']) as String)
          .toSet();
      final missing = entries.where((e) => !foundRefs.contains(e.ref));
      if (missing.isNotEmpty) {
        for (final m in missing) {
          await removeRegistryEntry(m.ref);
        }
        _entries = entries.where((e) => foundRefs.contains(e.ref)).toList();
      }

      // 참석자 수 — E2EE 응답은 rsvp_status, 레거시는 status
      // 이 조회가 실패해도 목록 자체는 표시 (카운트만 0으로)
      final ids = rows.map((r) => r['id'] as String).toList();
      final counts = <String, int>{};
      try {
        if (ids.isNotEmpty) {
          final responses = await client
              .from('response')
              .select('invitation_id,rsvp_status,status')
              .inFilter('invitation_id', ids);
          for (final r in responses as List) {
            if ((r['rsvp_status'] ?? r['status']) != 'attend') continue;
            final id = r['invitation_id'] as String;
            counts[id] = (counts[id] ?? 0) + 1;
          }
        }
      } catch (_) {}

      // 공지 배지 — notices 테이블 직접 조회 (anon SELECT grant).
      // 테이블 미생성/권한 미적용 환경은 조용히 스킵
      final noticeCounts = <String, int>{};
      final latestNotices = <String, String>{};
      try {
        if (ids.isNotEmpty) {
          final notices = await client
              .from('notices')
              .select('invitation_id,title,body,created_at')
              .inFilter('invitation_id', ids)
              .order('created_at', ascending: false);
          for (final n in notices as List) {
            final id = n['invitation_id'] as String;
            noticeCounts[id] = (noticeCounts[id] ?? 0) + 1;
            latestNotices.putIfAbsent(
              id,
              () => ((n['title'] as String?)?.isNotEmpty == true
                      ? n['title'] as String
                      : (n['body'] as String? ?? '')),
            );
          }
        }
      } catch (_) {}

      // 레지스트리 최신순 유지 (서버 정렬 대신 저장 순서 사용)
      final order = {for (var i = 0; i < _entries.length; i++) _entries[i].ref: i};
      rows.sort((a, b) {
        final ra = (a['slug'] ?? a['id']) as String;
        final rb = (b['slug'] ?? b['id']) as String;
        return (order[ra] ?? 9999).compareTo(order[rb] ?? 9999);
      });

      // 숨김 항목 분리 — 메인 목록은 visible만, 숨긴 항목은 별도 섹션
      String rowRef(Map<String, dynamic> r) =>
          (r['slug'] ?? r['id']) as String;
      final visible =
          rows.where((r) => !hiddenRefs.contains(rowRef(r))).toList();
      final hidden =
          rows.where((r) => hiddenRefs.contains(rowRef(r))).toList();

      if (mounted) {
        setState(() {
          _invitations = visible;
          _hiddenInvitations = hidden;
          _attendeeCounts = counts;
          _noticeCounts = noticeCounts;
          _latestNotices = latestNotices;
          _loading = false;
          _loadFailed = false;
        });
      }
    } catch (_) {
      // 조회 실패 — "저장된 초대장 없음"과 구분해 오류+재시도 표시
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  String _roleOf(String ref) {
    for (final e in _entries) {
      if (e.ref == ref) return e.role;
    }
    return 'received';
  }

  Future<void> _hide(String ref) async {
    await setRegistryHidden(ref, true);
    if (mounted) _loadInvitations();
  }

  /// 숨긴 초대장 복원 — hidden 플래그 해제
  Future<void> _restore(String ref) async {
    await setRegistryHidden(ref, false);
    if (mounted) _loadInvitations();
  }

  /// 키 백업 — JSON 파일 생성 후 경로 안내 팝업 → 공유 시트로 저장 위치 선택
  Future<void> _exportKeys() async {
    try {
      final result = await exportKeyBackup();
      if (!mounted) return;
      if (result.itemCount == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('백업할 키가 없습니다.')),
        );
        return;
      }
      // 경로 안내 팝업 — 파일 생성 위치 + 공유 방법 안내
      final share = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('키 백업 파일이 생성되었습니다'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '파일 위치',
                style: TextStyle(fontSize: 12, color: kSubText),
              ),
              const SizedBox(height: 4),
              SelectableText(
                result.file.path,
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: kText,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '"공유하기"를 누르면 저장할 위치(다운로드/드라이브 등)를 선택할 수 있습니다.',
                style: TextStyle(fontSize: 12, height: 1.5, color: kSubText),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('닫기'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('공유하기'),
            ),
          ],
        ),
      );
      if (share != true || !mounted) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(result.file.path)]),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('백업 파일 생성에 실패했습니다.')),
        );
      }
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

  /// 카드 '삭제' → 이 기기 레지스트리에서만 완전 삭제 (서버 데이터는 유지)
  Future<void> _deleteLocal(String ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('초대장 삭제', style: TextStyle(color: kInk)),
        content: const Text(
          '이 기기의 목록에서만 삭제됩니다.\n서버의 초대장과 다른 기기의 목록에는 영향이 없습니다.',
          style: TextStyle(color: kInk),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(foregroundColor: kInk),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await removeRegistryEntry(ref);
      if (mounted) _loadInvitations();
    }
  }

  /// 카드 '관리(수정/삭제)' → 관리자 화면. 삭제 시 레지스트리 정리 후 목록 갱신
  Future<void> _openAdmin(Map<String, dynamic> inv) async {
    final ref = (inv['slug'] ?? inv['id']) as String;
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            InvitationAdminScreen(invitationRef: ref, invitation: inv),
      ),
    );
    if (!mounted) return;
    if (result == 'deleted') {
      await removeRegistryEntry(ref);
    }
    _loadInvitations();
  }

  /// 역할 탭 칩 — 선택 시 진한 배경, 비선택 시 흐린 배경
  Widget _roleTab(String label, int count, String tab) {
    final selected = _listTab == tab;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _listTab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? kInk : kCard,
          border: Border.all(color: selected ? kInk : const Color(0xFFE5E0D8)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '$label $count',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: selected ? Colors.white : kSubText,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 역할별 필터링 — 탭에 따라 표시 목록 분리
    final madeCount = _entries.where((e) => e.role == 'made').length;
    final receivedCount = _entries.length - madeCount;
    bool rowIsMade(Map<String, dynamic> r) =>
        _roleOf((r['slug'] ?? r['id']) as String) == 'made';
    final wantMade = _listTab == 'made';
    final tabInvitations = _invitations
        .where((r) => rowIsMade(r) == wantMade)
        .toList();
    final tabHidden = _hiddenInvitations
        .where((r) => rowIsMade(r) == wantMade)
        .toList();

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
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                16 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              children: [
                // 역할 탭 — 초대한/초대받은 초대장 분리
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: _roleTab('초대한 초대장', madeCount, 'made'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _roleTab('초대받은 초대장', receivedCount, 'received'),
                      ),
                    ],
                  ),
                ),
                // 키 백업 — 초대한 초대장이 있는 탭에서만, 만든 사람에게만 노출
                // (암호화 키는 생성자 기기에만 존재하므로 받은 사람에게는 불필요)
                if (_listTab == 'made' &&
                    _entries.any((e) => e.role == 'made')) ...[
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '🔑 키 백업',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: kText,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '암호화 키·관리 토큰·초대장 목록을 JSON으로 저장합니다. 기기를 바꾸기 전에 백업하세요.',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.4,
                                color: kSubText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: _exportKeys,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding:
                              const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: const Text('백업', style: TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ],
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_loadFailed)
                  AppCard(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Text(
                            '초대장 목록을 불러오지 못했습니다.\n네트워크 연결을 확인 후 다시 시도하세요.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kSubText, fontSize: 13),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () {
                              setState(() => _loading = true);
                              _loadInvitations();
                            },
                            child: const Text('다시 시도'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (tabInvitations.isEmpty)
                  AppCard(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          tabHidden.isNotEmpty
                              ? '표시 중인 초대장이 없습니다.\n아래 \'숨긴 초대장\'에서 복원하세요.'
                              : _listTab == 'made'
                                  ? '초대한 초대장이 없습니다.\n초대장을 만들면 여기에 표시됩니다.'
                                  : '초대받은 초대장이 없습니다.\n초대장 링크를 열면 여기에 자동으로 저장됩니다.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: kSubText, fontSize: 13),
                        ),
                      ),
                    ),
                  )
                else
                  for (final inv in tabInvitations)
                    _InvitationCard(
                      invitation: inv,
                      attendeeCount: _attendeeCounts[inv['id']] ?? 0,
                      noticeCount: _noticeCounts[inv['id']] ?? 0,
                      latestNotice: _latestNotices[inv['id']],
                      role: _roleOf((inv['slug'] ?? inv['id']) as String),
                      onHide: () =>
                          _hide((inv['slug'] ?? inv['id']) as String),
                      // 관리(수정/삭제)는 만든 사람에게만 — 받은 초대장에는 미노출
                      onManage: _roleOf((inv['slug'] ?? inv['id']) as String) ==
                              'made'
                          ? () => _openAdmin(inv)
                          : null,
                      // 삭제는 받은 초대장에만 — 이 기기 레지스트리에서만 제거
                      onDelete: _roleOf((inv['slug'] ?? inv['id']) as String) !=
                              'made'
                          ? () => _deleteLocal(
                              (inv['slug'] ?? inv['id']) as String,
                            )
                          : null,
                      onTap: () => _open((inv['slug'] ?? inv['id']) as String),
                    ),
                // 숨긴 초대장 — 펼치면 복원 가능 (현재 탭 역할만 표시)
                if (tabHidden.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(
                        '숨긴 초대장 ${tabHidden.length}개',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: kSubText,
                        ),
                      ),
                      children: [
                        for (final inv in tabHidden)
                          _InvitationCard(
                            invitation: inv,
                            attendeeCount: _attendeeCounts[inv['id']] ?? 0,
                            noticeCount: _noticeCounts[inv['id']] ?? 0,
                            latestNotice: _latestNotices[inv['id']],
                            role: _roleOf(
                              (inv['slug'] ?? inv['id']) as String,
                            ),
                            onRestore: () => _restore(
                              (inv['slug'] ?? inv['id']) as String,
                            ),
                            onTap: () =>
                                _open((inv['slug'] ?? inv['id']) as String),
                          ),
                      ],
                    ),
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

/// 초대장 카드 — 썸네일 + 제목 + 부제 + 역할/잠금 표시 + 숨기기
class _InvitationCard extends StatelessWidget {
  const _InvitationCard({
    required this.invitation,
    required this.attendeeCount,
    this.noticeCount = 0,
    this.latestNotice,
    required this.role,
    this.onHide,
    this.onManage,
    this.onDelete,
    this.onRestore,
    required this.onTap,
  });

  final Map<String, dynamic> invitation;
  final int attendeeCount;
  final int noticeCount;
  final String? latestNotice;
  final String role;
  final VoidCallback? onHide;
  final VoidCallback? onManage; // '관리(수정/삭제)' — 관리자 화면 진입
  final VoidCallback? onDelete; // '삭제' — 이 기기 레지스트리에서만 제거
  final VoidCallback? onRestore; // 숨긴 항목 복원 — 설정 시 숨기기 대신 표시
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final imageUrl = invitation['place_image_url'] as String?;
    final capacity = invitation['capacity'];
    final shareCount = invitation['share_count'] as int? ?? 0;
    final locked = invitation['locked'] == true;
    final subtitle = [
      formatEventAt(invitation['event_at'] as String?),
      invitation['place_name'] as String? ?? '',
      '$attendeeCount/${capacity ?? '-'}/명',
      if (shareCount > 0) '공유 $shareCount',
    ].where((s) => s.isNotEmpty).join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusCard),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              invitation['title'] as String? ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: kText,
                              ),
                            ),
                          ),
                          if (locked)
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Text('🔒', style: TextStyle(fontSize: 12)),
                            ),
                          if (noticeCount > 0)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Text(
                                '📢$noticeCount',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: kSubText),
                      ),
                      if (noticeCount > 0 && latestNotice != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '📢 $latestNotice',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.amber.shade800,
                            ),
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        '${role == 'made' ? '내가 만든 초대장' : '받음'}'
                        '${onRestore != null ? ' · 숨김' : ''}'
                        '${locked ? ' · 잠김' : ''}',
                        style: const TextStyle(fontSize: 11, color: kSubText),
                      ),
                    ],
                  ),
                ),
                if (onRestore != null)
                  IconButton(
                    icon: const Icon(Icons.visibility_outlined,
                        size: 18, color: kSubText),
                    tooltip: '다시 표시',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRestore,
                  ),
                const Icon(Icons.chevron_right, color: kSubText),
                  ],
                ),
                // 하단 관리 버튼 — 웹 목록과 동일 (수정/삭제 + 목록 숨기기)
                // 관리는 만든 사람에게만, 숨기기는 모두에게 노출
                if (onManage != null ||
                    onHide != null ||
                    onDelete != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        if (onManage != null)
                          TextButton(
                            onPressed: onManage,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              '관리(수정/삭제)',
                              style: TextStyle(fontSize: 12, color: kSubText),
                            ),
                          ),
                        if (onManage != null && onHide != null)
                          const SizedBox(width: 16),
                        if (onHide != null)
                          TextButton(
                            onPressed: onHide,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              '목록에서 숨기기',
                              style: TextStyle(fontSize: 12, color: kSubText),
                            ),
                          ),
                        if (onDelete != null) ...[
                          if (onManage != null || onHide != null)
                            const SizedBox(width: 16),
                          TextButton(
                            onPressed: onDelete,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              '삭제',
                              style: TextStyle(fontSize: 12, color: kSubText),
                            ),
                          ),
                        ],
                      ],
                    ),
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
      width: 56,
      height: 56,
      color: kLine,
      child: const Icon(Icons.event_outlined, color: kSubText),
    );
  }
}
