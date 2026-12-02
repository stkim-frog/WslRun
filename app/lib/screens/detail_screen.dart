import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../util.dart';

/// 초대장 상세/응답 화면 (05_App_UX_Design §3.3)
class InvitationDetailScreen extends StatefulWidget {
  const InvitationDetailScreen({super.key, required this.invitationId});

  final String invitationId;

  @override
  State<InvitationDetailScreen> createState() => _InvitationDetailScreenState();
}

class _InvitationDetailScreenState extends State<InvitationDetailScreen> {
  final _nameController = TextEditingController();
  Map<String, dynamic>? _inv;
  List<dynamic> _responses = [];
  List<dynamic> _related = [];
  final Map<String, int> _repeatCounts = {};
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String? _responseMessage;
  String _response = '';
  int _attendeeCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = Supabase.instance.client;
      final ref = widget.invitationId;
      final query = uuidRe.hasMatch(ref)
          ? client.from('invitation').select().eq('id', ref)
          : client.from('invitation').select().eq('slug', ref);
      final data = await query.maybeSingle();
      if (data == null) {
        setState(() {
          _error = '초대장을 찾을 수 없습니다.';
          _loading = false;
        });
        return;
      }
      final responses = await client
          .from('response')
          .select('guest_name,status')
          .eq('invitation_id', data['id']);
      final att = (responses as List)
          .where((r) => r['status'] == 'attend')
          .length;

      // 관련 모임 추천 — 같은 장소 우선, 이후 일시 가까운 순 최대 3건
      final since = DateTime.now()
          .subtract(const Duration(days: 7))
          .toIso8601String();
      final candidates = await client
          .from('invitation')
          .select('id,slug,title,event_at,place_name,place_image_url')
          .neq('id', data['id'])
          .gte('event_at', since)
          .order('event_at')
          .limit(50);
      final invEventAt =
          DateTime.tryParse(data['event_at'] as String? ?? '') ??
          DateTime.now();
      final scored =
          (candidates as List).map((c) {
            final samePlace =
                (data['place_name'] as String?)?.trim().toLowerCase() ==
                    (c['place_name'] as String?)?.trim().toLowerCase() &&
                (data['place_name'] as String?)?.trim().isNotEmpty == true;
            final cEventAt =
                DateTime.tryParse(c['event_at'] as String? ?? '') ??
                DateTime.now();
            final diffDays = cEventAt.difference(invEventAt).inHours.abs() / 24;
            return {'row': c, 'score': (samePlace ? 1000 : 0) - diffDays};
          }).toList()..sort(
            (a, b) => (b['score'] as num).compareTo(a['score'] as num),
          );
      final related = scored
          .take(3)
          .map((e) => e['row'] as Map<String, dynamic>)
          .toList();

      // 재참여 멤버 — 이 초대장 응답자 중 다른 모임에도 참석한 사람
      final names = (responses as List)
          .map((r) => r['guest_name'] as String?)
          .whereType<String>()
          .where((n) => n.trim().isNotEmpty)
          .toSet()
          .toList();
      final repeat = <String, int>{};
      if (names.isNotEmpty) {
        final allMine = await client
            .from('response')
            .select('guest_name,invitation_id')
            .eq('status', 'attend')
            .inFilter('guest_name', names);
        final seen = <String, Set<String>>{};
        for (final r in allMine as List) {
          final name = r['guest_name'] as String;
          (seen[name] ??= {}).add(r['invitation_id'] as String);
        }
        for (final e in seen.entries) {
          if (e.value.length > 1) repeat[e.key] = e.value.length;
        }
      }

      setState(() {
        _inv = Map<String, dynamic>.from(data);
        _responses = responses;
        _related = related;
        _repeatCounts
          ..clear()
          ..addAll(repeat);
        _attendeeCount = att;
        _loading = false;
      });
      unawaited(recordRecentInvitation(ref, data['title'] as String? ?? ''));
    } catch (_) {
      setState(() {
        _error = '초대장을 불러오지 못했습니다.';
        _loading = false;
      });
    }
  }

  Future<void> _submitResponse(String response) async {
    if (_inv == null || _submitting) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _responseMessage = '이름을 입력하세요.');
      return;
    }
    setState(() {
      _submitting = true;
      _responseMessage = null;
    });
    try {
      final client = Supabase.instance.client;
      final result = await client.rpc(
        'respond_to_invitation_v2',
        params: {
          'p_invitation': _inv!['id'],
          'p_name': name,
          'p_status': response,
          'p_invited_via': 'app',
        },
      );
      if (result is Map && result['ok'] == true) {
        unawaited(recordRespondedName(name));
        setState(() {
          _responseMessage = '응답이 등록되었습니다.';
          _nameController.clear();
          _response = '';
        });
        _load();
      } else {
        setState(() => _responseMessage = '응답 등록에 실패했습니다. (정원 초과 가능성)');
      }
    } catch (_) {
      setState(() => _responseMessage = '응답 등록에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _share() async {
    final inv = _inv!;
    final ref = (inv['slug'] ?? inv['id']) as String;
    // 카카오 스크랩 호환 — 쿼리/프래그먼트 대신 /r/ 경로로 유입 추적 (next.config rewrite → ?ref=)
    final shareUrl = '$siteUrl/i/$ref/r/$ref';
    // 공유 카운트 증가 (실패해도 공유는 진행)
    unawaited(
      Supabase.instance.client
          .rpc('increment_share_count', params: {'p_invitation': inv['id']})
          .then((_) {}, onError: (_) {}),
    );
    try {
      // 카카오톡 네이티브 공유 — 피드 템플릿으로 사진+제목+링크 직접 전송 (스크랩 지연/타임아웃 회피)
      final description = (inv['description'] as String?)?.trim();
      final info = [
        formatEventAt(inv['event_at'] as String?),
        inv['place_name'] as String? ?? '',
      ].where((s) => s.isNotEmpty).join(' · ');
      final descLines = [
        if (info.isNotEmpty) info,
        if (description != null && description.isNotEmpty) '안내: $description',
      ].join('\n');
      final imageUrl = inv['place_image_url'] as String?;
      final template = FeedTemplate(
        content: Content(
          title: inv['title'] as String? ?? '오프라인 초대장',
          description: descLines.isEmpty ? null : descLines,
          imageUrl: imageUrl != null ? Uri.parse(imageUrl) : null,
          link: Link(
            webUrl: Uri.parse(shareUrl),
            mobileWebUrl: Uri.parse(shareUrl),
          ),
        ),
        buttonTitle: '초대장 보기',
      );
      await ShareClient.instance.shareDefault(template: template);
    } catch (e) {
      // 카카오톡 미설치/SDK 실패 시 텍스트 공유 폴백
      final description = (inv['description'] as String?)?.trim();
      final info = [
        formatEventAt(inv['event_at'] as String?),
        inv['place_name'] as String? ?? '',
      ].where((s) => s.isNotEmpty).join(' · ');
      final buffer = StringBuffer('[오프라인 초대장] ${inv['title']}');
      if (info.isNotEmpty) buffer.write('\n$info');
      if (description != null && description.isNotEmpty) {
        buffer.write('\n안내: $description');
      }
      buffer.write('\n$shareUrl');
      await Share.share(buffer.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _brandHeader(eventAt: _inv?['event_at'] as String?),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  /// 브랜드 로고 — 화면 끝까지 전체 폭, 좌상단에 뒤로가기 버튼 오버레이
  /// 로고 위에 이벤트 시작 카운트다운 표시
  Widget _brandHeader({String? eventAt}) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          if (eventAt != null) EventCountdown(eventAt: eventAt),
          Stack(
            children: [
              Image.asset(
                'assets/slowrun_logo.png',
                width: double.infinity,
                fit: BoxFit.fitWidth,
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Material(
                  color: Colors.white.withValues(alpha: 0.85),
                  shape: const CircleBorder(),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, size: 20, color: kInk),
                    onPressed: () => Navigator.of(context).maybePop(),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: kSubText)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('다시 시도')),
            ],
          ),
        ),
      );
    }
    final inv = _inv!;
    final capacity = inv['capacity'] as int? ?? 0;
    final remaining = (capacity - _attendeeCount).clamp(0, capacity);
    final isFull = remaining <= 0;
    final days = daysUntil(inv['event_at'] as String?);
    final description = inv['description'] as String?;
    final imageUrl = inv['place_image_url'] as String?;

    return RefreshIndicator(
      color: kYellow,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 히어로 이미지
          if (imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusCard),
              child: Image.network(
                imageUrl,
                height: 200,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if (imageUrl != null) const SizedBox(height: 16),
          // 제목 + 상태 뱃지
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  inv['title'] as String? ?? '',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                    color: kText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isFull)
                const StatusBadge(text: '정원 마감', color: kDanger)
              else if (days >= 0 && days <= 7)
                StatusBadge(text: 'D-$days', color: Colors.blue.shade700),
            ],
          ),
          // 안내 메시지 — 별도 라벨
          if (description != null && description.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              '안내',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: kSubText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: const TextStyle(fontSize: 15, height: 1.6, color: kText),
            ),
          ],
          const SizedBox(height: 16),
          // 정보 불릿 카드
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoBullet(
                  label: '일시',
                  value: formatEventAt(inv['event_at'] as String?),
                ),
                InfoBullet(
                  label: '장소',
                  value: inv['place_name'] as String? ?? '-',
                ),
                if ((inv['place_address'] as String?)?.isNotEmpty ?? false)
                  InfoBullet(
                    label: '주소',
                    value: inv['place_address'] as String,
                  ),
                InfoBullet(
                  label: '정원',
                  value: '선착순 $capacity석 (현재 남은 자리: $remaining석)',
                ),
              ],
            ),
          ),
          // 음식점 홈페이지 링크 버튼
          if ((inv['place_url'] as String?)?.isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: kInk,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () {
                final url = Uri.tryParse(inv['place_url'] as String);
                if (url != null) {
                  unawaited(
                    launchUrl(url, mode: LaunchMode.externalApplication),
                  );
                }
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('홈페이지 바로가기'),
            ),
          ],
          const SizedBox(height: 14),
          // 참석 현황 카드
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '참석 현황',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '$_attendeeCount / $capacity명',
                      style: const TextStyle(color: kSubText, fontSize: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: capacity > 0
                        ? (_attendeeCount / capacity).clamp(0.0, 1.0)
                        : 0,
                    minHeight: 8,
                    backgroundColor: kLine,
                    valueColor: AlwaysStoppedAnimation(
                      isFull ? kDanger : kYellow,
                    ),
                  ),
                ),
                if (_responses.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final r in _responses)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.person_outline,
                            size: 16,
                            color: kSubText,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              r['guest_name'] as String? ?? '',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                          if ((_repeatCounts[r['guest_name'] as String?] ?? 0) >
                              1)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Text(
                                '${_repeatCounts[r['guest_name'] as String?]}회',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.blue.shade700,
                                ),
                              ),
                            ),
                          Text(
                            switch (r['status']) {
                              'attend' => '참석',
                              'maybe' => '미정',
                              _ => '불참',
                            },
                            style: TextStyle(
                              fontSize: 13,
                              color: r['status'] == 'attend'
                                  ? Colors.green.shade700
                                  : kSubText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 응답 카드
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '참석 응답',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameController,
                  decoration: fieldDecoration('이름'),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'attend',
                      label: Text('참석'),
                      icon: Icon(Icons.check),
                    ),
                    ButtonSegment(
                      value: 'maybe',
                      label: Text('미정'),
                      icon: Icon(Icons.help_outline),
                    ),
                    ButtonSegment(
                      value: 'decline',
                      label: Text('불참'),
                      icon: Icon(Icons.close),
                    ),
                  ],
                  selected: _response.isEmpty ? {} : {_response},
                  onSelectionChanged: _submitting
                      ? null
                      : (s) => setState(() => _response = s.first),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? kYellow
                          : Colors.transparent,
                    ),
                    foregroundColor: WidgetStateProperty.all(kText),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: primaryButtonStyle(),
                  onPressed: (_submitting || _response.isEmpty || isFull)
                      ? null
                      : () => _submitResponse(_response),
                  child: Text(_submitting ? '등록 중...' : '응답 보내기'),
                ),
                if (isFull)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      '정원이 마감되었습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kDanger, fontSize: 13),
                    ),
                  ),
                if (_responseMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _responseMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.green, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 공유 버튼
          OutlinedButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
            label: const Text('공유하기'),
            style: secondaryButtonStyle(),
          ),
          const SizedBox(height: 14),
          // 관리자 — 초대장별 토큰 인증 후 일시 재설정/정원 추가
          _AdminSection(
            invitationRef: (inv['slug'] ?? inv['id']) as String,
            eventAt: inv['event_at'] as String? ?? '',
            isFull: isFull,
            adminToken: inv['admin_token'] as String? ?? '',
            onChanged: _load,
            onDeleted: () => Navigator.of(context).maybePop(),
          ),
          // 관련 모임 추천
          if (_related.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              '이런 모임도 있어요',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: kSubText,
              ),
            ),
            const SizedBox(height: 8),
            for (final r in _related)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(kRadiusCard),
                    onTap: () {
                      final rid = (r['slug'] ?? r['id']) as String;
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              InvitationDetailScreen(invitationId: rid),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          if (r['place_image_url'] != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                r['place_image_url'] as String,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox(width: 48, height: 48),
                              ),
                            )
                          else
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: kYellow.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.directions_run,
                                color: kText,
                              ),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r['title'] as String? ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  [
                                    formatEventAt(r['event_at'] as String?),
                                    r['place_name'] as String? ?? '',
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: kSubText,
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
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// 관리자 섹션 — 초대장별 admin_token 인증 후 일시 재설정/정원 추가
/// (웹 /i/[id]?t= 관리자 패널과 동일 기능, /api/admin 경유)
class _AdminSection extends StatefulWidget {
  const _AdminSection({
    required this.invitationRef,
    required this.eventAt,
    required this.isFull,
    required this.adminToken,
    required this.onChanged,
    required this.onDeleted,
  });

  final String invitationRef;
  final String eventAt;
  final bool isFull;
  final String adminToken;
  final VoidCallback onChanged;
  final VoidCallback onDeleted;

  @override
  State<_AdminSection> createState() => _AdminSectionState();
}

class _AdminSectionState extends State<_AdminSection> {
  final _tokenController = TextEditingController();
  final _countController = TextEditingController(text: '2');
  bool _verified = false;
  bool _busy = false;
  bool _showToken = false;
  String? _message;

  String get _prefKey => 'wslrun_admin_app:${widget.invitationRef}';

  @override
  void initState() {
    super.initState();
    _restoreToken();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _countController.dispose();
    super.dispose();
  }

  Future<void> _restoreToken() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == null || saved.isEmpty || !mounted) return;
    _tokenController.text = saved;
    await _call('verify');
  }

  /// /api/admin 호출 — {ok:true} 또는 {ok:false,reason} 반환
  Future<Map<String, dynamic>?> _api(
    String action, [
    Map<String, dynamic>? extra,
  ]) async {
    try {
      final client = HttpClient();
      final req = await client.postUrl(Uri.parse('$siteUrl/api/admin'));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'ref': widget.invitationRef,
          'token': _tokenController.text.trim(),
          'action': action,
          ...?extra,
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _call(String action, [Map<String, dynamic>? extra]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api(action, extra);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result?['ok'] == true) {
      if (action == 'verify') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKey, _tokenController.text.trim());
        setState(() {
          _verified = true;
          _message = '관리자 인증되었습니다.';
        });
      } else if (action == 'delete') {
        widget.onDeleted();
      } else {
        setState(() => _message = '처리되었습니다.');
        widget.onChanged();
      }
    } else {
      final reason = result?['reason'];
      setState(() {
        _verified = action == 'verify' ? false : _verified;
        _message = reason == 'unauthorized'
            ? '관리자 토큰이 올바르지 않습니다.'
            : '처리에 실패했습니다.';
      });
    }
  }

  Future<void> _reschedule() async {
    final current =
        DateTime.tryParse(widget.eventAt)?.toLocal() ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final dt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    await _call('reschedule', {'eventAt': dt.toIso8601String()});
  }

  Future<void> _addCapacity() async {
    final n = int.tryParse(_countController.text.trim()) ?? 0;
    if (n <= 0 || n > 100) {
      setState(() => _message = '1~100 사이의 숫자를 입력하세요.');
      return;
    }
    await _call('add_capacity', {'increment': n});
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('초대장 삭제'),
        content: const Text('이 초대장과 모든 응답이 삭제됩니다. 되돌릴 수 없습니다. 계속할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('삭제', style: TextStyle(color: kDanger)),
          ),
        ],
      ),
    );
    if (ok == true) await _call('delete');
  }

  bool get _isPast {
    final event = DateTime.tryParse(widget.eventAt);
    return event != null && event.isBefore(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '관리자',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 4),
          const Text(
            '초대장 생성 링크의 ?t= 값(관리자 토큰)을 입력하세요.',
            style: TextStyle(fontSize: 12, color: kSubText),
          ),
          const SizedBox(height: 10),
          if (!_verified) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tokenController,
                    obscureText: true,
                    decoration: fieldDecoration('관리자 토큰'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy ? null : () => _call('verify'),
                  child: Text(_busy ? '...' : '인증'),
                ),
              ],
            ),
            // 이 기기에 저장된 토큰이 없으면 초대장 토큰을 직접 확인 가능
            if (!_verified) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => setState(() => _showToken = !_showToken),
                child: Row(
                  children: [
                    Icon(
                      _showToken
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 14,
                      color: kSubText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _showToken ? '토큰 숨기기' : '관리자 토큰 확인',
                      style: const TextStyle(fontSize: 12, color: kSubText),
                    ),
                  ],
                ),
              ),
              if (_showToken && widget.adminToken.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SelectableText(
                    widget.adminToken,
                    style: const TextStyle(
                      fontSize: 12,
                      color: kText,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ] else ...[
            Row(
              children: [
                const Icon(Icons.verified, size: 16, color: Colors.green),
                const SizedBox(width: 4),
                const Expanded(
                  child: Text(
                    '인증됨',
                    style: TextStyle(fontSize: 13, color: Colors.green),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.remove(_prefKey);
                    _tokenController.clear();
                    setState(() => _verified = false);
                  },
                  child: const Text(
                    '해제',
                    style: TextStyle(fontSize: 12, color: kSubText),
                  ),
                ),
              ],
            ),
            if (_isPast) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '예약 시간이 지났습니다',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy ? null : _reschedule,
                      child: const Text('일시 다시 설정'),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.isFull) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: kDanger.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kDanger.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '정원이 마감되었습니다',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: kDanger,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _countController,
                            keyboardType: TextInputType.number,
                            decoration: fieldDecoration('추가 인원'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _busy ? null : _addCapacity,
                          child: const Text('정원 추가'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('초대장 삭제'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kDanger,
                side: BorderSide(color: kDanger.withValues(alpha: 0.4)),
              ),
            ),
          ],
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: kSubText, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

/// 이벤트 시작까지 남은 시간을 1초 단위로 갱신하는 카운트다운 (오픈런)
class EventCountdown extends StatefulWidget {
  const EventCountdown({super.key, required this.eventAt});

  final String eventAt;

  @override
  State<EventCountdown> createState() => _EventCountdownState();
}

class _EventCountdownState extends State<EventCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = DateTime.tryParse(widget.eventAt);
    if (event == null) return const SizedBox.shrink();
    final diff = event.difference(DateTime.now());

    final String digits;
    final String label;
    if (diff.isNegative) {
      digits = '00:00:00';
      label = '시작 시간이 지났습니다';
    } else {
      final days = diff.inDays;
      final h = diff.inHours.remainder(24);
      final m = diff.inMinutes.remainder(60);
      final s = diff.inSeconds.remainder(60);
      final hhmmss =
          '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
      digits = days > 0 ? 'D-$days  $hhmmss' : hhmmss;
      label = '시작까지';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: kSubText)),
          Text(
            digits,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: kInk,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
