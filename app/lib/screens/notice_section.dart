import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../image_upload.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';

/// 공지사항 섹션 — 수신자: 목록+확인 버튼 / 주최자(isMaker): 작성·수정·삭제+통계+공유
/// 서버: web/src/app/api/notices (GET 목록 / POST read·unread·create·update·delete)
class NoticeSection extends StatefulWidget {
  const NoticeSection({
    super.key,
    required this.invitationRef,
    required this.invitationTitle,
    required this.isMaker,
  });

  final String invitationRef;
  final String invitationTitle;
  final bool isMaker;

  @override
  State<NoticeSection> createState() => _NoticeSectionState();
}

class _NoticeSectionState extends State<NoticeSection> {
  List<Map<String, dynamic>> _notices = [];
  int? _attendeeCount;
  String? _readerKey;
  String? _adminToken;
  bool _loaded = false;
  bool _composing = false;
  String? _editingId;
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  String get _shareUrl => '$siteUrl/i/${widget.invitationRef}/r/${widget.invitationRef}';

  Future<void> _load() async {
    try {
      final key = await getOrCreateRespondentKey(widget.invitationRef);
      String? token;
      if (widget.isMaker) {
        final prefs = await SharedPreferences.getInstance();
        token = prefs.getString('wslrun_admin_app:${widget.invitationRef}');
      }
      final params = <String, String>{
        'invitation': widget.invitationRef,
        'reader': key,
      };
      if (token != null) params['admin'] = token;
      final uri = Uri.parse('$siteUrl/api/notices')
          .replace(queryParameters: params);
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _readerKey = key;
        _adminToken = token;
        if (data['ok'] == true) {
          _notices = [
            for (final n in (data['notices'] as List? ?? []))
              Map<String, dynamic>.from(n as Map),
          ];
          _attendeeCount =
              (data['stats'] as Map?)?['attendeeCount'] as int?;
        }
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<Map<String, dynamic>?> _post(Map<String, dynamic> payload) async {
    try {
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/notices'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _toggleRead(Map<String, dynamic> n) async {
    final key = _readerKey;
    if (key == null || _busy) return;
    final read = !(n['readByMe'] == true);
    final noticeId = n['id'] as String;
    setState(() {
      _notices = [
        for (final x in _notices)
          if (x['id'] == noticeId)
            {
              ...x,
              'readByMe': read,
              'readCount': ((x['readCount'] as int? ?? 0) + (read ? 1 : -1))
                  .clamp(0, 1 << 30),
            }
          else
            x,
      ];
    });
    await _post({
      'ref': widget.invitationRef,
      'action': read ? 'read' : 'unread',
      'noticeId': noticeId,
      'readerKey': key,
    });
    unawaited(_load()); // 응답자 여부 집계는 서버만 앎 — 재조회
  }

  void _openCreate() {
    setState(() {
      _editingId = null;
      _titleCtrl.clear();
      _bodyCtrl.clear();
      _composing = true;
      _error = null;
    });
  }

  void _openEdit(Map<String, dynamic> n) {
    setState(() {
      _editingId = n['id'] as String;
      _titleCtrl.text = (n['title'] as String?) ?? '';
      _bodyCtrl.text = (n['body'] as String?) ?? '';
      _composing = true;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final token = _adminToken;
    final body = _bodyCtrl.text.trim();
    if (token == null || _busy) return;
    if (body.isEmpty) {
      setState(() => _error = '내용을 입력해주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await _post({
      'ref': widget.invitationRef,
      'token': token,
      'action': _editingId == null ? 'create' : 'update',
      if (_editingId != null) 'noticeId': _editingId,
      'title': _titleCtrl.text.trim(),
      'body': body,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (res?['ok'] == true) {
      setState(() {
        _composing = false;
        _editingId = null;
      });
      _titleCtrl.clear();
      _bodyCtrl.clear();
      await _load();
    } else {
      setState(() => _error = '저장에 실패했습니다. 다시 시도해주세요.');
    }
  }

  Future<void> _remove(Map<String, dynamic> n) async {
    final token = _adminToken;
    if (token == null || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('공지 삭제', style: TextStyle(color: kInk)),
        content: const Text('이 공지를 삭제할까요?', style: TextStyle(color: kInk)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final res = await _post({
      'ref': widget.invitationRef,
      'token': token,
      'action': 'delete',
      'noticeId': n['id'],
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (res?['ok'] == true) await _load();
  }

  Future<void> _share(Map<String, dynamic> n) async {
    final raw = (n['title'] as String?)?.isNotEmpty == true
        ? n['title'] as String
        : (n['body'] as String? ?? '');
    final summary = raw.length > 80 ? raw.substring(0, 80) : raw;
    try {
      final template = FeedTemplate(
        content: Content(
          title: '📢 ${widget.invitationTitle} — 새 공지',
          description: summary,
          imageUrl: Uri.tryParse('$r2ImageBase/og-default.png'),
          link: Link(
            webUrl: Uri.parse(_shareUrl),
            mobileWebUrl: Uri.parse(_shareUrl),
          ),
        ),
        buttonTitle: '공지 확인하기',
      );
      await ShareClient.instance.shareDefault(template: template);
    } catch (_) {
      await SharePlus.instance.share(
        ShareParams(
          text:
              '📢 ${widget.invitationTitle} — 새 공지\n$summary\n$_shareUrl',
        ),
      );
    }
  }

  String _fmtDate(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    return '${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    // 공지 없음 + 비주최자 → 섹션 숨김
    if (_loaded && _notices.isEmpty && !widget.isMaker) {
      return const SizedBox.shrink();
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '📢 공지${_notices.isNotEmpty ? ' ${_notices.length}건' : ''}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              if (widget.isMaker && !_composing)
                TextButton(
                  onPressed: _openCreate,
                  child: const Text('공지 작성'),
                ),
            ],
          ),
          if (_composing) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _titleCtrl,
              maxLength: 80,
              decoration: const InputDecoration(
                hintText: '제목 (선택)',
                isDense: true,
                counterText: '',
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _bodyCtrl,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(
                hintText: '공지 내용 (예: 장소가 A에서 B로 변경되었습니다)',
                isDense: true,
                counterText: '',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 12, color: kDanger),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy
                        ? '저장 중...'
                        : _editingId == null
                            ? '공지 등록'
                            : '수정 저장'),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() {
                    _composing = false;
                    _editingId = null;
                  }),
                  child: const Text('취소'),
                ),
              ],
            ),
          ],
          for (final n in _notices) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kYellow.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: kYellow.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _fmtDate(n['createdAt'] as String? ?? ''),
                        style: const TextStyle(fontSize: 11, color: kSubText),
                      ),
                      Text(
                        '${n['readCount'] ?? 0}명 확인',
                        style: const TextStyle(fontSize: 11, color: kSubText),
                      ),
                    ],
                  ),
                  if ((n['title'] as String?)?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        n['title'] as String,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      n['body'] as String? ?? '',
                      style: const TextStyle(fontSize: 14, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => _toggleRead(n),
                        style: FilledButton.styleFrom(
                          backgroundColor: n['readByMe'] == true
                              ? kLine
                              : kYellow,
                          foregroundColor: n['readByMe'] == true
                              ? kSubText
                              : Colors.black87,
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        child: Text(
                          n['readByMe'] == true ? '✓ 확인함' : '확인했습니다',
                        ),
                      ),
                      if (widget.isMaker) ...[
                        OutlinedButton(
                          onPressed: () => _share(n),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 32),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            textStyle: const TextStyle(fontSize: 12),
                          ),
                          child: const Text('카톡 공유'),
                        ),
                        TextButton(
                          onPressed: () => _openEdit(n),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 32),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('수정'),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _remove(n),
                          style: TextButton.styleFrom(
                            foregroundColor: kDanger,
                            minimumSize: const Size(0, 32),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('삭제'),
                        ),
                      ],
                    ],
                  ),
                  if (widget.isMaker && _attendeeCount != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '참석자 확인 ${n['respondentReadCount'] ?? 0}/$_attendeeCount명'
                        '${(n['readCount'] as int? ?? 0) > (n['respondentReadCount'] as int? ?? 0) ? ' · 링크 확인 ${(n['readCount'] as int) - (n['respondentReadCount'] as int? ?? 0)}명' : ''}',
                        style: const TextStyle(fontSize: 11, color: kSubText),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (!_loaded)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
