import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../e2ee.dart';
import '../image_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'admin_screen.dart';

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
  Uint8List? _decryptedImage;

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
      // admin_token은 anon SELECT 권한이 없음 — 필수 컬럼만 명시 조회 (select * 금지)
      final columns =
          'id,slug,title,description,event_at,place_name,place_address,'
          'place_image_url,place_image_enc_path,place_url,capacity,'
          'share_count,rec_count,created_at';
      final query = uuidRe.hasMatch(ref)
          ? client.from('invitation').select(columns).eq('id', ref)
          : client.from('invitation').select(columns).eq('slug', ref);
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
      unawaited(_loadDecryptedImage(data));
    } catch (_) {
      setState(() {
        _error = '초대장을 불러오지 못했습니다.';
        _loading = false;
      });
    }
  }

  /// E2EE 장소 사진 — 이 기기에 키가 있으면 암호문을 복호화해 원본 표시.
  /// 키가 없으면(링크 수신자가 앱으로 직접 진입 등) 공개 미리보기가 표시됨.
  Future<void> _loadDecryptedImage(Map<String, dynamic> inv) async {
    final encPath = inv['place_image_enc_path'] as String?;
    if (encPath == null || encPath.isEmpty) return;
    final key = await loadImageKey(inv['id'] as String);
    if (key == null) return;
    try {
      final client = Supabase.instance.client;
      final encBytes = await client.storage.from(encBucket).download(encPath);
      final plain = await decryptPlaceImage(encBytes, key);
      if (plain != null && mounted) {
        setState(() => _decryptedImage = plain);
      }
    } catch (_) {
      // 복호화/다운로드 실패 — 미리보기로 폴백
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

  /// 우상단 "..." → 관리자 화면 (수정/삭제). 저장/삭제 후 돌아오면 목록 갱신
  Future<void> _openAdmin() async {
    final inv = _inv;
    if (inv == null) return;
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvitationAdminScreen(
          invitationRef: (inv['slug'] ?? inv['id']) as String,
          invitation: inv,
        ),
      ),
    );
    if (!mounted) return;
    if (result == 'deleted') {
      Navigator.of(context).maybePop();
    } else if (result == true) {
      _load();
    }
  }

  Future<void> _share() async {
    final inv = _inv!;
    final ref = (inv['slug'] ?? inv['id']) as String;
    // 카카오 스크랩 호환 — 쿼리/프래그먼트 대신 /r/ 경로로 유입 추적 (next.config rewrite → ?ref=)
    // E2EE 키가 이 기기에 있으면 #k= fragment로 함께 전달 (서버 미전송)
    var shareUrl = '$siteUrl/i/$ref/r/$ref';
    final imageKey = await loadImageKey(inv['id'] as String);
    if (imageKey != null) shareUrl = '$shareUrl#k=$imageKey';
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

  /// 브랜드 로고 — 화면 끝까지 전체 폭
  /// 로고 아래 카운트다운 카드 좌우에 뒤로가기/관리자 버튼 배치
  Widget _circleIconButton(IconData icon, VoidCallback onPressed) {
    return Material(
      color: Colors.white.withValues(alpha: 0.85),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, size: 20, color: kInk),
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      ),
    );
  }

  Widget _brandHeader({String? eventAt}) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Image.asset(
              'assets/thinkthenrun_logo.png',
              width: double.infinity,
              fit: BoxFit.fitWidth,
            ),
          ),
          if (eventAt != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Stack(
                children: [
                  EventCountdown(eventAt: eventAt),
                  Positioned(
                    left: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _circleIconButton(
                        Icons.arrow_back,
                        () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _circleIconButton(Icons.more_horiz, _openAdmin),
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
              child: Row(
                children: [
                  _circleIconButton(
                    Icons.arrow_back,
                    () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  _circleIconButton(Icons.more_horiz, _openAdmin),
                ],
              ),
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
          // 히어로 이미지 — E2EE 복호화 성공 시 원본, 아니면 공개 미리보기
          if (_decryptedImage != null || imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusCard),
              child: _decryptedImage != null
                  ? Image.memory(
                      _decryptedImage!,
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    )
                  : Image.network(
                      imageUrl!,
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
          if (_decryptedImage != null || imageUrl != null)
            const SizedBox(height: 16),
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
    final bool pulse;
    if (diff.isNegative) {
      digits = '00:00:00';
      label = '시작 시간이 지났습니다';
      pulse = false;
    } else {
      final days = diff.inDays;
      final h = diff.inHours.remainder(24);
      final m = diff.inMinutes.remainder(60);
      final s = diff.inSeconds.remainder(60);
      final hhmmss =
          '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
      digits = days > 0 ? 'D-$days  $hhmmss' : hhmmss;
      label = days > 0 ? '시작까지' : '곧 시작!';
      pulse = diff.inHours < 1;
    }

    // 회색 톤 통일 — 숫자 kSubText, 배경 kLine, 1시간 이내만 점멸
    const digitColor = kSubText;
    const bgColor = kLine;

    // 매초 리빌드되므로 초 단위 홀짝으로 점멸 효과
    final dimmed = pulse && DateTime.now().second.isOdd;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: digitColor.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 400),
              opacity: dimmed ? 0.45 : 1.0,
              child: Text(
                digits,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: digitColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
