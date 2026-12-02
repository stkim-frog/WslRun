import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../e2ee.dart';
import '../image_crypto.dart';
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
  Uint8List? _imageBytes;
  String? _imageMime;
  bool _verified = false;
  bool _busy = false;
  String? _message;
  bool _formReady = false;

  String get _prefKey => 'wslrun_admin_app:${widget.invitationRef}';

  @override
  void initState() {
    super.initState();
    _restoreToken();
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
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _restoreToken() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == null || saved.isEmpty || !mounted) return;
    _tokenController.text = saved;
    await _api('verify');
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
        _message = '관리자 인증되었습니다.';
      });
      _fillForm();
    } else {
      setState(() {
        _verified = false;
        _message = result?['reason'] == 'unauthorized'
            ? '관리자 토큰이 올바르지 않습니다.'
            : '인증에 실패했습니다.';
      });
    }
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _eventAt ?? now.add(const Duration(days: 1)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eventAt ?? now),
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
      Navigator.of(context).pop(true);
    } else {
      setState(
        () => _message = result?['reason'] == 'unauthorized'
            ? '관리자 토큰이 올바르지 않습니다.'
            : '저장에 실패했습니다.',
      );
    }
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
    return Scaffold(
      appBar: AppBar(title: const Text('관리자')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_verified) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '관리자 인증',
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
                    decoration: fieldDecoration('관리자 토큰'),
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
            _buildEditForm(),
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
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _pickImage,
            icon: const Icon(Icons.image_outlined, size: 18),
            label: Text(
              _imageBytes == null ? '장소 사진 변경 (선택)' : '사진 선택됨 — 다시 선택',
            ),
          ),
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
}
