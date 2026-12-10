import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../image_upload.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'pixabay_search_screen.dart';

/// 공지사항 섹션 — 수신자: 목록+확인 버튼 / 주최자(isMaker): 작성·수정·삭제+통계+공유
/// 서버: web/src/app/api/notices (GET 목록 / POST read·unread·create·update·delete)
class NoticeSection extends StatefulWidget {
  const NoticeSection({
    super.key,
    required this.invitationRef,
    required this.invitationTitle,
    required this.isMaker,
    this.shareImageUrl,
  });

  final String invitationRef;
  final String invitationTitle;
  final bool isMaker;

  /// 공지 사진 없을 때 카톡 공유 이미지 폴백 — 초대장 대표 이미지
  final String? shareImageUrl;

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
  // 공지 사진 — _formImageUrl: 등록/수정 시 전송할 R2 URL (null=삭제)
  String? _formImageUrl;
  String? _formImageLocal; // 기기 로컬 미리보기 경로
  bool _uploading = false;
  // Pixabay/AI 추천 사진 — {id, thumb, full}
  List<Map<String, dynamic>> _suggestions = [];
  bool _suggestLoading = false;
  // AI 작성 — 한 줄 입력 → 제목/본문 자동 채움
  final _aiInput = TextEditingController();
  bool _aiWriting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _aiInput.dispose();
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

  void _resetForm() {
    _titleCtrl.clear();
    _bodyCtrl.clear();
    _formImageUrl = null;
    _formImageLocal = null;
  }

  void _openCreate() {
    setState(() {
      _editingId = null;
      _resetForm();
      _composing = true;
      _error = null;
    });
  }

  void _openEdit(Map<String, dynamic> n) {
    setState(() {
      _editingId = n['id'] as String;
      _titleCtrl.text = (n['title'] as String?) ?? '';
      _bodyCtrl.text = (n['body'] as String?) ?? '';
      _formImageUrl = n['imageUrl'] as String?;
      _formImageLocal = null;
      _composing = true;
      _error = null;
    });
  }

  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _formImageLocal = picked.path;
        _formImageUrl = null; // 새 파일 — 제출 시 업로드
      });
    } catch (_) {}
  }

  void _removeImage() {
    setState(() {
      _formImageLocal = null;
      _formImageUrl = null;
    });
  }

  /// Pixabay/AI 추천 사진 선택 — full URL 다운로드 → R2 공개 업로드 → _formImageUrl
  Future<void> _pickRemotePhoto(Map<String, dynamic> photo) async {
    final full = photo['full'] as String? ?? '';
    if (full.isEmpty) return;
    try {
      final res = await http
          .get(Uri.parse(full))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw StateError('download failed');
      final up = await uploadImageBytes('public', res.bodyBytes, 'image/jpeg');
      if (!mounted) return;
      if (up != null && up.url.isNotEmpty) {
        setState(() {
          _formImageUrl = up.url;
          _formImageLocal = null;
        });
      } else {
        _snack('사진을 가져오지 못했습니다.');
      }
    } catch (_) {
      if (mounted) _snack('사진을 가져오지 못했습니다.');
    }
  }

  /// Pixabay 검색 화면 — 선택 사진을 _pickRemotePhoto로 연결
  Future<void> _openPixabaySearch() async {
    final photo = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const PixabaySearchScreen()),
    );
    if (photo != null && mounted) await _pickRemotePhoto(photo);
  }

  /// AI 추천 — 공지 제목/내용 키워드로 Pixabay 사진 후보 조회
  Future<void> _loadSuggestions() async {
    final raw =
        '${widget.invitationTitle} 공지: ${_titleCtrl.text} ${_bodyCtrl.text}'
            .trim();
    await _loadSuggestionsFor(raw.isEmpty ? widget.invitationTitle : raw);
  }

  Future<void> _loadSuggestionsFor(String context) async {
    if (_suggestLoading) return;
    setState(() => _suggestLoading = true);
    try {
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/pixabay-suggest'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'context': context}),
          )
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['photos'] is List) {
        setState(() {
          _suggestions = List<Map<String, dynamic>>.from(
            (data['photos'] as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
        });
      }
    } catch (_) {
      // 추천 실패는 조용히 — 수동 검색/업로드로 진행 가능
    } finally {
      if (mounted) setState(() => _suggestLoading = false);
    }
  }

  /// AI 작성 — 한 줄 입력을 공지 제목/본문으로 변환해 폼에 채움
  Future<void> _runAiWrite() async {
    final text = _aiInput.text.trim();
    if (text.isEmpty || _aiWriting) return;
    setState(() => _aiWriting = true);
    try {
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/ai-compose'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'text': text, 'kind': 'notice'}),
          )
          .timeout(const Duration(seconds: 60));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final v = data['data'] as Map<String, dynamic>?;
      final body = v?['body'] as String?;
      if (data['ok'] != true || v == null || body == null) {
        if (mounted) {
          setState(() => _error = 'AI 작성에 실패했습니다. 다시 시도해주세요.');
        }
        return;
      }
      setState(() {
        _titleCtrl.text = (v['title'] as String?) ?? '';
        _bodyCtrl.text = body;
      });
      // 작성된 내용으로 사진 추천 갱신
      final ctx =
          '${widget.invitationTitle} 공지: ${_titleCtrl.text} ${_bodyCtrl.text}'
              .trim();
      unawaited(_loadSuggestionsFor(ctx.isEmpty ? widget.invitationTitle : ctx));
    } catch (_) {
      if (mounted) {
        setState(() => _error = '네트워크 오류로 AI 작성에 실패했습니다.');
      }
    } finally {
      if (mounted) setState(() => _aiWriting = false);
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg)));
  }

  // 공지 사진 업로드 — kind=public (R2 pub-*)
  Future<String?> _uploadNoticeImage(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) return null;
      final uploaded = await uploadImageBytes('public', bytes, 'image/jpeg');
      return uploaded?.url;
    } catch (_) {
      return null;
    }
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
    // 새 사진 선택 시 먼저 업로드 — 실패하면 등록 중단
    var imageUrl = _formImageUrl;
    final local = _formImageLocal;
    if (local != null) {
      setState(() => _uploading = true);
      imageUrl = await _uploadNoticeImage(local);
      if (!mounted) return;
      setState(() => _uploading = false);
      if (imageUrl == null) {
        setState(() {
          _busy = false;
          _error = '사진 업로드에 실패했습니다. 다시 시도해주세요.';
        });
        return;
      }
    }
    final res = await _post({
      'ref': widget.invitationRef,
      'token': token,
      'action': _editingId == null ? 'create' : 'update',
      if (_editingId != null) 'noticeId': _editingId,
      'title': _titleCtrl.text.trim(),
      'body': body,
      'imageUrl': imageUrl,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (res?['ok'] == true) {
      setState(() {
        _composing = false;
        _editingId = null;
      });
      _resetForm();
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
    // 공유 이미지 — 공지 사진 → 초대장 대표 이미지 → OG 기본 이미지 순
    final imgUrl = (n['imageUrl'] as String?)?.isNotEmpty == true
        ? n['imageUrl'] as String
        : (widget.shareImageUrl?.isNotEmpty == true
            ? widget.shareImageUrl!
            : '$r2ImageBase/og-default.png');
    try {
      final template = FeedTemplate(
        content: Content(
          title: '📢 ${widget.invitationTitle} — 새 공지',
          description: summary,
          imageUrl: Uri.tryParse(imgUrl),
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
            // AI 작성 — 한 줄 입력 → 제목/본문 자동 채움
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _aiInput,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _runAiWrite(),
                    decoration: fieldDecoration(
                      null,
                      hint: '✨ AI로 공지 작성 — 변경 사항을 적으면 제목·본문을 채워드립니다 (예: 장소가 B식당으로 변경)',
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton.tonal(
                  onPressed: _aiWriting ? null : _runAiWrite,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(
                    _aiWriting ? '작성 중…' : 'AI 작성',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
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
            const SizedBox(height: 8),
            // 공지 사진 첨부 — 로컬 미리보기 또는 기존 R2 이미지
            const Text(
              '🖼️ 실사사진첨부',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kSubText),
            ),
            const SizedBox(height: 4),
            if (_formImageLocal != null ||
                (_formImageLocal == null && _formImageUrl != null))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: _formImageLocal != null
                          ? Image.file(
                              File(_formImageLocal!),
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            )
                          : Image.network(
                              _formImageUrl!,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox(width: 64, height: 64),
                            ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _removeImage,
                      child: const Text('사진 삭제',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.photo_library_outlined, size: 15),
                      label: const Text('앨범',
                          style: TextStyle(fontSize: 11)),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openPixabaySearch,
                      icon: const Icon(Icons.search, size: 15),
                      label: const Text('Pixabay',
                          style: TextStyle(fontSize: 11)),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _suggestLoading ? null : _loadSuggestions,
                      icon: _suggestLoading
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome, size: 15),
                      label: Text(
                        _suggestLoading ? '추천 중' : 'AI추천',
                        style: const TextStyle(fontSize: 11),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
            // AI 추천 사진 후보 — 탭하면 선택
            if (_suggestLoading || _suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '✨ 공지 내용에 맞는 사진 추천 — 탭하여 선택',
                      style: TextStyle(fontSize: 11, color: kSubText),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 64,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _suggestions.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, i) {
                          final p = _suggestions[i];
                          final thumb = p['thumb'] as String? ?? '';
                          return GestureDetector(
                            onTap: () => _pickRemotePhoto(p),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: thumb.isEmpty
                                  ? Container(
                                      width: 64,
                                      height: 64,
                                      color: kLine,
                                    )
                                  : Image.network(
                                      thumb,
                                      width: 64,
                                      height: 64,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          Container(
                                        width: 64,
                                        height: 64,
                                        color: kLine,
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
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
                    onPressed: _busy || _uploading ? null : _submit,
                    child: Text(_uploading
                        ? '사진 업로드 중...'
                        : _busy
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
                  if ((n['imageUrl'] as String?)?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          n['imageUrl'] as String,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const SizedBox.shrink(),
                        ),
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
