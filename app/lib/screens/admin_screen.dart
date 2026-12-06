import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../e2ee.dart';
import '../image_crypto.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';

/// 초대장 관리자 화면 — 토큰 인증 후 내용 수정/삭제 (/api/admin 경유)
class InvitationAdminScreen extends StatefulWidget {
  const InvitationAdminScreen({
    super.key,
    required this.invitationRef,
    required this.invitation,
  });

  final String invitationRef;
  final Map<String, dynamic> invitation;

  @override
  State<InvitationAdminScreen> createState() => _InvitationAdminScreenState();
}

class _InvitationAdminScreenState extends State<InvitationAdminScreen> {
  final _tokenController = TextEditingController();
  final _title = TextEditingController();
  final _capacity = TextEditingController();
  final _placeName = TextEditingController();
  final _placeAddress = TextEditingController();
  final _placeUrl = TextEditingController();
  final _description = TextEditingController();
  DateTime? _eventAt;
  DateTime? _quickEventAt;
  Uint8List? _imageBytes;
  String? _imageMime;
  bool _verified = false;
  bool _busy = false;
  String? _message;
  bool _formReady = false;
  // 저장/재설정/초기화 등 변경 성공 시 true — 뒤로가기 pop 결과로 상세 화면 갱신에 사용
  bool _changed = false;
  // 응답 E2EE — 복호화된 응답 목록 (index → {a,s}) + 키 상태
  List<dynamic> _respRows = [];
  final Map<int, Map<String, String>> _respDecrypted = {};
  bool _respKeyMissing = false;
  // 인사말 복사 — 링크 자동 포함 기본 템플릿, 사용자 수정 가능 (REQ-035 ⑰)
  // 만든 사람(role='made')에게만 표시
  bool _isMaker = false;
  late final TextEditingController _shareMsg = TextEditingController(
    text: buildShareMessage(widget.invitation, widget.invitationRef),
  );

  String get _prefKey => 'wslrun_admin_app:${widget.invitationRef}';

  /// AI 생성 이미지(place-images/ai/) 사용 여부 — AI 시안은 사진 변경 UI를 숨긴다
  bool get _isAiImage {
    final u = widget.invitation['place_image_url'] as String? ?? '';
    return u.contains('/place-images/ai/');
  }

  @override
  void initState() {
    super.initState();
    _restoreToken();
    _checkMaker();
  }

  /// 이 기기에서 만든 초대장인지 — 레지스트리 role='made' (인사말 복사 표시 조건)
  Future<void> _checkMaker() async {
    try {
      final entries = await getRegistry();
      final slug = widget.invitation['slug'] as String?;
      final isMaker = entries.any(
        (e) =>
            e.role == 'made' &&
            (e.ref == widget.invitationRef ||
                (slug != null && e.ref == slug)),
      );
      if (mounted) setState(() => _isMaker = isMaker);
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [
      _tokenController,
      _title,
      _capacity,
      _placeName,
      _placeAddress,
      _placeUrl,
      _description,
      _shareMsg,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 저장된 토큰이 있으면 자동 인증 — 만든 사람 기기에서는 토큰 입력 없이
  /// 수정/삭제 화면이 바로 열림 (실패 시 수동 입력 폼 표시)
  Future<void> _restoreToken() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == null || saved.isEmpty || !mounted) return;
    _tokenController.text = saved;
    await _verify();
  }

  /// /api/admin 호출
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

  void _fillForm() {
    if (_formReady) return;
    final inv = widget.invitation;
    _title.text = inv['title'] as String? ?? '';
    _capacity.text = '${inv['capacity'] ?? ''}';
    _placeName.text = inv['place_name'] as String? ?? '';
    _placeAddress.text = inv['place_address'] as String? ?? '';
    _placeUrl.text = inv['place_url'] as String? ?? '';
    _description.text = inv['description'] as String? ?? '';
    _eventAt = DateTime.tryParse(inv['event_at'] as String? ?? '')?.toLocal();
    _quickEventAt = _eventAt;
    _formReady = true;
  }

  Future<void> _verify() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api('verify');
    if (!mounted) return;
    setState(() => _busy = false);
    if (result?['ok'] == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, _tokenController.text.trim());
      setState(() {
        _verified = true;
        _message = '초대자 인증되었습니다.';
      });
      _fillForm();
      unawaited(_loadResponses());
    } else {
      setState(() {
        _verified = false;
        _message = result?['reason'] == 'unauthorized'
            ? '초대자 토큰이 올바르지 않습니다.'
            : '인증에 실패했습니다.';
      });
    }
  }

  /// 응답 목록 로드 + E2EE 복호화 — 개인키는 생성자 기기에만 존재
  Future<void> _loadResponses() async {
    final inv = widget.invitation;
    final invId = inv['id'] as String?;
    if (invId == null) return;
    try {
      final rows = await Supabase.instance.client
          .from('response')
          .select('guest_name,status,ciphertext,rsvp_status,created_at')
          .eq('invitation_id', invId)
          .order('created_at');
      final decrypted = <int, Map<String, String>>{};
      var keyMissing = false;
      final hasPub = (inv['response_pubkey'] as String?)?.isNotEmpty ?? false;
      final priv = await loadResponseKey(invId);
      if (hasPub) {
        if (priv == null) {
          keyMissing = true;
        } else {
          for (var i = 0; i < rows.length; i++) {
            final ct = rows[i]['ciphertext'] as String?;
            if (ct == null) continue;
            final d = await decryptResponse(priv, ct);
            if (d != null) decrypted[i] = d;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _respRows = rows;
        _respDecrypted
          ..clear()
          ..addAll(decrypted);
        _respKeyMissing = keyMissing;
      });
    } catch (_) {
      // 응답 목록 로드 실패는 관리자 기능에만 영향 — 무시
    }
  }

  /// 레거시 초대장(공개키 없음) — 이 기기에서 키쌍 생성 후 공개키 등록
  Future<void> _enableRespEncryption() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final pair = await generateResponseKeyPair();
      final invId = widget.invitation['id'] as String?;
      if (invId != null) await saveResponseKey(invId, pair);
      final result = await _api('set_resp_pubkey', {
        'respPubkey': pair.publicB64,
      });
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = result?['ok'] == true
            ? '응답 암호화가 활성화되었습니다. 이후 응답부터 암호화됩니다.'
            : '암호화 키 등록에 실패했습니다.';
      });
      if (result?['ok'] == true) unawaited(_loadResponses());
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = '암호화 키 생성에 실패했습니다.';
        });
      }
    }
  }

  Map<String, String>? _respDisplay(int i) {
    final d = _respDecrypted[i];
    if (d != null) return d;
    final r = _respRows[i] as Map;
    final name = r['guest_name'] as String?;
    if (name == null || name.trim().isEmpty) return null;
    return {'a': name, 's': (r['status'] ?? 'maybe') as String};
  }

  Widget _buildResponseList() {
    final hasPub =
        (widget.invitation['response_pubkey'] as String?)?.isNotEmpty ??
            false;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '응답 목록 (${_respRows.length})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          if (!hasPub) ...[
            const Text(
              '이 초대장은 응답 암호화가 꺼져 있습니다 (평문 저장).',
              style: TextStyle(fontSize: 12, color: kSubText),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _enableRespEncryption,
              child: const Text('응답 암호화 활성화'),
            ),
          ] else if (_respKeyMissing) ...[
            const Text(
              '⚠️ 이 기기에 복호화 키가 없습니다. 초대장을 만든 기기에서만 응답 내용을 볼 수 있습니다.',
              style: TextStyle(fontSize: 12, color: Colors.orange),
            ),
          ] else if (_respRows.isEmpty) ...[
            const Text(
              '아직 응답이 없습니다.',
              style: TextStyle(fontSize: 12, color: kSubText),
            ),
          ] else ...[
            for (var i = 0; i < _respRows.length; i++)
              if (_respDisplay(i) case final d?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d['a']!,
                              style: const TextStyle(fontSize: 14),
                            ),
                            if ((d['m'] ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Text(
                                  '💬 ${d['m']}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: kSubText,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        switch (d['s']) {
                          'attend' => '참석',
                          'maybe' => '미정',
                          _ => '불참',
                        },
                        style: TextStyle(
                          fontSize: 13,
                          color: d['s'] == 'attend'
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
    );
  }

  /// 날짜/시간 선택 팝업 테마 — 앱 primary(노랑)가 선택 텍스트/다이얼 숫자로
  /// 쓰여 문구가 노란색으로 보이는 문제를 검정 계열로 오버라이드
  Widget _pickerTheme(Widget? child) {
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        colorScheme: base.colorScheme.copyWith(
          primary: kInk,
          onPrimary: Colors.white,
          secondary: kInk,
          onSecondary: Colors.white,
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    );
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _eventAt ?? now.add(const Duration(days: 1)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
      builder: (ctx, child) => _pickerTheme(child),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eventAt ?? now),
      builder: (ctx, child) => _pickerTheme(child),
    );
    if (time == null) return;
    setState(() {
      _eventAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    final isPng =
        bytes.length > 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    setState(() {
      _imageBytes = bytes;
      _imageMime = isPng ? 'image/png' : 'image/jpeg';
    });
  }

  /// 새 이미지가 있으면 E2EE 처리 후 미리보기+암호문 업로드.
  /// 반환: {url, encPath, key} — 실패 시 null
  Future<Map<String, String>?> _uploadImage() async {
    final bytes = _imageBytes;
    if (bytes == null) return null;
    try {
      final processed = await processPlaceImage(bytes, _title.text.trim());
      final client = Supabase.instance.client;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final prevPath = 'prev-$ts.jpg';
      await client.storage.from(publicBucket).uploadBinary(
        prevPath,
        processed.previewBytes,
        fileOptions: FileOptions(contentType: 'image/jpeg', upsert: false),
      );
      final url = client.storage.from(publicBucket).getPublicUrl(prevPath);
      final encPath = 'enc-$ts.bin';
      await client.storage.from(encBucket).uploadBinary(
        encPath,
        processed.encBytes,
        fileOptions: FileOptions(
          contentType: 'application/octet-stream',
          upsert: false,
        ),
      );
      return {'url': url, 'encPath': encPath, 'key': processed.keyB64};
    } catch (_) {
      // E2EE 실패 폴백 — 기존 공개 업로드 (워터마크 없음)
      final ext = _imageMime == 'image/png' ? 'png' : 'jpg';
      final path = 'app-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage
          .from('place-images')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _imageMime!, upsert: false),
          );
      return {
        'url': Supabase.instance.client.storage
            .from('place-images')
            .getPublicUrl(path),
      };
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final title = _title.text.trim();
    final capacity = int.tryParse(_capacity.text.trim()) ?? 0;
    if (title.isEmpty || _eventAt == null || capacity <= 0) {
      setState(() => _message = '제목/일시/정원을 확인해주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    Map<String, String>? uploaded;
    if (_imageBytes != null) {
      try {
        uploaded = await _uploadImage();
      } catch (_) {
        if (mounted) {
          setState(() {
            _busy = false;
            _message = '사진 업로드에 실패했습니다.';
          });
        }
        return;
      }
    }
    final result = await _api('update', {
      'title': title,
      'eventAt': _eventAt!.toUtc().toIso8601String(),
      'capacity': capacity,
      'placeName': _placeName.text.trim(),
      'placeAddress': _placeAddress.text.trim(),
      'placeUrl': _placeUrl.text.trim(),
      'description': _description.text.trim(),
      if (uploaded != null) 'imageUrl': uploaded['url'],
      if (uploaded?['encPath'] != null)
        'imageEncPath': uploaded!['encPath'],
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (result?['ok'] == true) {
      // E2EE 키는 이 기기에만 저장 — 공유 링크에는 #k= fragment로 전달됨
      final key = uploaded?['key'];
      final invId = widget.invitation['id'] as String?;
      if (key != null && invId != null) {
        await saveImageKey(invId, key);
      }
      // 화면 유지 — 저장 성공 메시지만 표시 (뒤로가기 시 true 반환)
      setState(() {
        _changed = true;
        _message = '저장되었습니다.';
      });
    } else {
      setState(
        () => _message = result?['reason'] == 'unauthorized'
            ? '초대자 토큰이 올바르지 않습니다.'
            : '저장에 실패했습니다.',
      );
    }
  }

  /// 참석 인원 전체 초기화 — 웹 관리자 패널의 reset과 동일
  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('참석 인원 초기화'),
        content: const Text('모든 참석/불참/미정 응답을 삭제하고 정원을 초기화합니다. 계속할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('초기화', style: TextStyle(color: kDanger)),
          ),
        ],
      ),
    );
    if (ok != true || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api('reset');
    if (!mounted) return;
    setState(() => _busy = false);
    setState(() => _message = result?['ok'] == true
        ? '응답이 초기화되었습니다.'
        : '초기화에 실패했습니다.');
    if (result?['ok'] == true) {
      setState(() => _changed = true);
      unawaited(_loadResponses());
    }
  }

  /// 정원 추가 — 웹 관리자 패널의 add_capacity와 동일
  Future<void> _addCapacity(int increment) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api('add_capacity', {'increment': increment});
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result?['ok'] == true
          ? '정원이 $increment석 추가되었습니다.'
          : '정원 추가에 실패했습니다.';
    });
    if (result?['ok'] == true) setState(() => _changed = true);
  }

  /// 링크 잠금/해제 — 일시 비활성화(데이터 보존), 영구 삭제와 분리 (REQ-034)
  Future<void> _toggleLock() async {
    if (_busy) return;
    final locked = widget.invitation['locked'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(locked ? '잠금 해제' : '링크 잠금'),
        content: Text(
          locked
              ? '초대장 링크의 잠금을 해제합니다.'
              : '링크를 잠급니다. 초대받은 사람은 더 이상 열 수 없으며 데이터는 보존됩니다.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(locked ? '해제' : '잠금'),
          ),
        ],
      ),
    );
    if (ok != true || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api('set_locked', {'locked': !locked});
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result?['ok'] == true
          ? (locked ? '잠금이 해제되었습니다.' : '링크가 잠겼습니다.')
          : '처리에 실패했습니다. (마이그레이션 확인)';
    });
    if (result?['ok'] == true) setState(() => _changed = true);
  }

  /// 목록에서 숨기기 — 이 기기 레지스트리의 hidden 플래그만 설정.
  /// 서버 데이터는 유지되며 목록의 '숨긴 초대장' 섹션에서 복원 가능 (웹과 동일).
  Future<void> _hideFromList() async {
    if (_busy) return;
    try {
      final entries = await getRegistry();
      final slug = widget.invitation['slug'] as String?;
      String? target;
      for (final e in entries) {
        if (e.ref == widget.invitationRef ||
            (slug != null && e.ref == slug)) {
          target = e.ref;
          break;
        }
      }
      if (target != null) {
        await setRegistryHidden(target, true);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '목록에서 숨겼습니다. 목록의 "숨긴 초대장"에서 복원할 수 있습니다.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {}
  }

  /// 일시 재설정 — 웹 관리자 패널의 reschedule과 동일
  Future<void> _pickQuickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _quickEventAt ?? now.add(const Duration(days: 1)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
      builder: (ctx, child) => _pickerTheme(child),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_quickEventAt ?? now),
      builder: (ctx, child) => _pickerTheme(child),
    );
    if (time == null) return;
    setState(() {
      _quickEventAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _reschedule() async {
    final at = _quickEventAt;
    if (at == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api('reschedule', {
      'eventAt': at.toUtc().toIso8601String(),
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result?['ok'] == true ? '일시가 변경되었습니다.' : '일시 변경에 실패했습니다.';
    });
    if (result?['ok'] == true) setState(() => _changed = true);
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
    if (ok != true || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _api('delete');
    if (!mounted) return;
    if (result?['ok'] == true) {
      Navigator.of(context).pop('deleted');
    } else {
      setState(() {
        _busy = false;
        _message = '삭제에 실패했습니다.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // 변경 작업 후에도 화면 유지 — 뒤로가기 시 변경 여부를 pop 결과로 전달
    // (상세 화면이 true 수신 시 _load()로 갱신)
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_changed ? true : null);
      },
      child: Scaffold(
      appBar: AppBar(title: const Text('초대자')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_verified) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '초대자 인증',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '초대장 생성 링크의 ?t= 값 또는 마스터 키를 입력하세요.',
                    style: TextStyle(fontSize: 12, color: kSubText),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _tokenController,
                    obscureText: true,
                    decoration: fieldDecoration('초대자 토큰'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    style: primaryButtonStyle(),
                    onPressed: _busy ? null : _verify,
                    child: Text(_busy ? '인증 중...' : '인증'),
                  ),
                ],
              ),
            ),
          ] else ...[
            if (_isMaker) ...[
              _buildShareMessageCard(),
              const SizedBox(height: 14),
            ],
            _buildEditForm(),
            const SizedBox(height: 14),
            _buildResponseList(),
            const SizedBox(height: 14),
            _buildQuickActions(),
            const SizedBox(height: 14),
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
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: kSubText, fontSize: 13),
              ),
            ),
        ],
      ),
      ),
    );
  }

  Widget _buildEditForm() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '초대장 수정',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: fieldDecoration('모임 이름 *')),
          const SizedBox(height: 10),
          InkWell(
            onTap: _pickDateTime,
            child: InputDecorator(
              decoration: fieldDecoration('일시 *'),
              child: Text(
                _eventAt == null
                    ? '날짜/시간 선택'
                    : formatEventAt(_eventAt!.toUtc().toIso8601String()),
                style: TextStyle(color: _eventAt == null ? kSubText : kText),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _capacity,
            keyboardType: TextInputType.number,
            decoration: fieldDecoration('정원 *'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _placeName, decoration: fieldDecoration('장소')),
          const SizedBox(height: 10),
          TextField(
            controller: _placeAddress,
            decoration: fieldDecoration('주소'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _placeUrl,
            keyboardType: TextInputType.url,
            decoration: fieldDecoration('홈페이지 링크'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            maxLines: 3,
            decoration: fieldDecoration('안내 메시지'),
          ),
          if (!_isAiImage) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.image_outlined, size: 18),
              label: Text(
                _imageBytes == null ? '장소 사진 변경 (선택)' : '사진 선택됨 — 다시 선택',
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            style: primaryButtonStyle(),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? '저장 중...' : '저장'),
          ),
        ],
      ),
    );
  }

  /// 인사말 복사 카드 — 카톡 수동 전송용, 링크 자동 포함 + 수정 가능
  Widget _buildShareMessageCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '카카오톡 대량전송을 위한 인사말 복사',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 4),
          const Text(
            '카카오톡에 직접 붙여넣을 메시지입니다. 링크가 자동 포함됩니다.',
            style: TextStyle(fontSize: 12, color: kSubText),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _shareMsg,
            maxLines: 7,
            minLines: 5,
            decoration: fieldDecoration('인사말'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: _shareMsg.text),
              );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('인사말이 복사되었습니다.')),
                );
              }
            },
            icon: const Icon(Icons.copy_outlined, size: 18),
            label: const Text('인사말 복사'),
            style: secondaryButtonStyle(),
          ),
        ],
      ),
    );
  }

  /// 빠른 작업 — 웹 상세 관리자 패널과 동일 기능 (초기화/정원 추가/일시 재설정)
  Widget _buildQuickActions() {
    final capacity = widget.invitation['capacity'] as int? ?? 0;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '빠른 작업',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          // 참석 인원 초기화
          OutlinedButton.icon(
            onPressed: _busy ? null : _reset,
            icon: const Icon(Icons.restart_alt, size: 18),
            label: const Text('참석 인원 전체 초기화'),
            style: OutlinedButton.styleFrom(
              foregroundColor: kDanger,
              side: BorderSide(color: kDanger.withValues(alpha: 0.4)),
            ),
          ),
          const SizedBox(height: 14),
          // 정원 추가
          Row(
            children: [
              const Expanded(
                child: Text('정원 추가', style: TextStyle(fontSize: 14)),
              ),
              Text('현재 $capacity석', style: const TextStyle(fontSize: 12, color: kSubText)),
              const SizedBox(width: 8),
              for (final n in [2, 5])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _addCapacity(n),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text('+$n'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // 링크 잠금/해제 — 일시 비활성화 (영구 삭제와 분리)
          OutlinedButton.icon(
            onPressed: _busy ? null : _toggleLock,
            icon: Icon(
              widget.invitation['locked'] == true
                  ? Icons.lock_open_outlined
                  : Icons.lock_outline,
              size: 18,
            ),
            label: Text(
              widget.invitation['locked'] == true
                  ? '링크 잠금 해제'
                  : '링크 잠금 (일시 중지)',
            ),
          ),
          const SizedBox(height: 14),
          // 목록에서 숨기기 — 서버 데이터는 유지, 이 기기 목록에서만 숨김 (복원 가능)
          OutlinedButton.icon(
            onPressed: _busy ? null : _hideFromList,
            icon: const Icon(Icons.visibility_off_outlined, size: 18),
            label: const Text('목록에서 숨기기'),
          ),
          const SizedBox(height: 14),
          // 일시 재설정
          Row(
            children: [
              const Expanded(
                child: Text('일시 재설정', style: TextStyle(fontSize: 14)),
              ),
              Flexible(
                child: Text(
                  _quickEventAt == null
                      ? '-'
                      : formatEventAt(_quickEventAt!.toUtc().toIso8601String()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: kSubText),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _busy ? null : _pickQuickDateTime,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('변경'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: _busy || _quickEventAt == null ? null : _reschedule,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('적용'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
