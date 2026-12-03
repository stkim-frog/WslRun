import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../e2ee.dart';
import '../image_crypto.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'detail_screen.dart';

/// 추가하기 탭 — 웹 생성 폼과 동일한 항목 (05_App_UX_Design §3.1)
class CreateInvitationScreen extends StatefulWidget {
  const CreateInvitationScreen({super.key});

  @override
  State<CreateInvitationScreen> createState() => _CreateInvitationScreenState();
}

class _CreateInvitationScreenState extends State<CreateInvitationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _title = TextEditingController();
  final _capacity = TextEditingController();
  final _placeName = TextEditingController();
  final _placeAddress = TextEditingController();
  final _placeUrl = TextEditingController();
  final _description = TextEditingController();
  DateTime? _eventAt;
  bool _dateError = false;
  XFile? _image;
  Uint8List? _imageBytes;
  // 사진 공개 범위 — Private(기본): E2EE+픽셀화 미리보기 / Public: 워터마크 공개 업로드
  bool _imagePrivate = true;
  bool _submitting = false;
  String? _message;

  @override
  void dispose() {
    for (final c in [
      _title,
      _capacity,
      _placeName,
      _placeAddress,
      _placeUrl,
      _description,
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _eventAt ?? now.add(const Duration(days: 1)),
      firstDate: now,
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
      _dateError = false;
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
    setState(() {
      _image = picked;
      _imageBytes = bytes;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      _scrollToTop();
      return;
    }
    if (_eventAt == null) {
      setState(() => _dateError = true);
      _scrollToTop();
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    try {
      final client = Supabase.instance.client;

      String? imageUrl;
      String? imageEncPath;
      String? imageKey;
      if (_image != null && _imageBytes != null) {
        try {
          // 워터마크 합성 → 풀사이즈(암호화 대상) + 픽셀화 미리보기 생성
          final processed = await processPlaceImage(
            _imageBytes!,
            _title.text.trim(),
          );
          if (_imagePrivate) {
            // Private — 미리보기(공개) + 암호문(private) 업로드, 키는 이 기기에만 저장
            final prevPath =
                'prev-${DateTime.now().millisecondsSinceEpoch}.jpg';
            await client.storage.from(publicBucket).uploadBinary(
              prevPath,
              processed.previewBytes,
              fileOptions:
                  FileOptions(contentType: 'image/jpeg', upsert: false),
            );
            imageUrl =
                client.storage.from(publicBucket).getPublicUrl(prevPath);
            final encPath =
                'enc-${DateTime.now().millisecondsSinceEpoch}.bin';
            await client.storage.from(encBucket).uploadBinary(
              encPath,
              processed.encBytes,
              fileOptions: FileOptions(
                contentType: 'application/octet-stream',
                upsert: false,
              ),
            );
            imageEncPath = encPath;
            imageKey = processed.keyB64;
          } else {
            // Public — 워터마크된 풀사이즈 JPEG를 공개 버킷에 업로드
            final path = 'pub-${DateTime.now().millisecondsSinceEpoch}.jpg';
            await client.storage.from(publicBucket).uploadBinary(
              path,
              processed.fullBytes,
              fileOptions:
                  FileOptions(contentType: 'image/jpeg', upsert: false),
            );
            imageUrl =
                client.storage.from(publicBucket).getPublicUrl(path);
          }
        } catch (_) {
          // E2EE 처리 실패 시 기존 직접 업로드 폴백
          final bytes = _imageBytes!;
          final isPng =
              bytes.length > 8 &&
              bytes[0] == 0x89 &&
              bytes[1] == 0x50 &&
              bytes[2] == 0x4E &&
              bytes[3] == 0x47;
          final ext = isPng ? 'png' : 'jpg';
          final mime = isPng ? 'image/png' : 'image/jpeg';
          final path = 'app-${DateTime.now().millisecondsSinceEpoch}.$ext';
          await client.storage
              .from('place-images')
              .uploadBinary(
                path,
                bytes,
                fileOptions: FileOptions(contentType: mime, upsert: false),
              );
          imageUrl = client.storage
              .from('place-images')
              .getPublicUrl(path);
        }
      }

      // 응답 E2EE 키쌍 — 공개키만 서버에 등록, 개인키는 이 기기에만 저장
      ResponseKeyPair? respKeyPair;
      try {
        respKeyPair = await generateResponseKeyPair();
      } catch (_) {
        respKeyPair = null;
      }

      final result = await client.rpc(
        'create_invitation_v4',
        params: {
          'p_title': _title.text.trim(),
          'p_event_at': _eventAt!.toUtc().toIso8601String(),
          'p_capacity': int.parse(_capacity.text.trim()),
          'p_description': _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
          'p_place_name': _placeName.text.trim().isEmpty
              ? null
              : _placeName.text.trim(),
          'p_place_address': _placeAddress.text.trim().isEmpty
              ? null
              : _placeAddress.text.trim(),
          'p_place_lat': null,
          'p_place_lng': null,
          'p_place_image_url': imageUrl,
          'p_place_url': _normalizeUrl(_placeUrl.text.trim()),
          'p_place_image_enc_path': imageEncPath,
          'p_response_pubkey': respKeyPair?.publicB64,
        },
      );

      final ok = result is Map && result['ok'] == true;
      if (!ok) {
        setState(() => _message = '초대장 생성에 실패했습니다.');
        return;
      }
      final slug = result['slug'] as String;
      final invId = result['id'] as String;
      // E2EE 키는 생성자 기기에만 저장 — 공유 링크에는 #k= fragment로 전달됨
      if (imageKey != null) {
        await saveImageKey(invId, imageKey);
      }
      if (respKeyPair != null) {
        await saveResponseKey(invId, respKeyPair);
      }
      // 폐쇄형 목록 — 만든 초대장을 기기 레지스트리에 'made'로 기록
      unawaited(
        recordRegistryVisit(slug, _title.text.trim(), role: 'made'),
      );
      if (!mounted) return;
      // 생성 성공 시 폼 초기화 — 탭 복귀 시 이전 입력값이 남지 않도록
      _title.clear();
      _capacity.clear();
      _placeName.clear();
      _placeAddress.clear();
      _placeUrl.clear();
      _description.clear();
      setState(() {
        _eventAt = null;
        _image = null;
        _imageBytes = null;
        _imagePrivate = true;
        _dateError = false;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('초대장이 생성되었습니다.')));
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InvitationDetailScreen(invitationId: slug),
        ),
      );
    } catch (_) {
      setState(() => _message = '초대장 생성에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// URL 정규화 — 스킴 없으면 https:// 부착, 파싱 불가 시 null
  static String? _normalizeUrl(String raw) {
    if (raw.isEmpty) return null;
    final withScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(raw)
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(withScheme);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return withScheme;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 폼 영역 — 길면 내부 스크롤
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              // 폼 카드
              AppCard(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 브랜드 워드마크 — 모임 이름 필드와 간격 없이 배치
                const SizedBox(
                  width: double.infinity,
                  child: Text(
                    '안심 모바일 초대장',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      color: kInk,
                    ),
                  ),
                ),
                TextFormField(
                  controller: _title,
                  decoration: fieldDecoration('모임 이름 *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '필수 항목입니다' : null,
                ),
                const SizedBox(height: 14),
                // 일시 — 피커 버튼 + 인라인 에러
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickDateTime,
                      icon: Icon(
                        Icons.event_outlined,
                        color: _dateError ? kDanger : kSubText,
                      ),
                      label: Text(
                        _eventAt == null
                            ? '일시 *'
                            : formatEventAt(_eventAt!.toIso8601String()),
                        style: TextStyle(
                          color: _dateError ? kDanger : kText,
                          fontSize: 15,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        alignment: Alignment.centerLeft,
                        side: BorderSide(color: _dateError ? kDanger : kLine),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(kRadiusField),
                        ),
                      ),
                    ),
                    if (_dateError)
                      const Padding(
                        padding: EdgeInsets.only(top: 6, left: 4),
                        child: Text(
                          '필수 항목입니다',
                          style: TextStyle(color: kDanger, fontSize: 12),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _capacity,
                  decoration: fieldDecoration('정원 *', hint: '예: 5'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    return (n == null || n <= 0) ? '1 이상의 숫자를 입력하세요' : null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _placeName,
                  decoration: fieldDecoration('장소'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _placeAddress,
                  decoration: fieldDecoration('주소'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _placeUrl,
                  decoration: fieldDecoration(
                    '홈페이지 링크',
                    hint: 'https://example.com',
                  ),
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 14),
                // 사진 공개 범위 — Private(기본) / Public 토글
                if (_image != null) ...[
                  const SizedBox(height: 14),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text('🔒 비공개'),
                        icon: Icon(Icons.lock_outline, size: 18),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('공개'),
                        icon: Icon(Icons.public, size: 18),
                      ),
                    ],
                    selected: {_imagePrivate},
                    onSelectionChanged: (s) =>
                        setState(() => _imagePrivate = s.first),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _imagePrivate
                        ? '사진이 암호화되어 초대장 안에서만 보입니다. 카톡 미리보기는 픽셀화+워터마크 이미지입니다.'
                        : '사진이 공개 이미지로 업로드됩니다. 누구나 볼 수 있습니다.',
                    style: const TextStyle(color: kSubText, fontSize: 12),
                  ),
                ],
                // 사진 — 썸네일 프리뷰 포함
                OutlinedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(
                    Icons.photo_library_outlined,
                    color: kSubText,
                  ),
                  label: Text(
                    _image == null ? '장소 사진' : '사진 변경',
                    style: const TextStyle(color: kText, fontSize: 15),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    alignment: Alignment.centerLeft,
                    side: const BorderSide(color: kLine),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(kRadiusField),
                    ),
                  ),
                ),
                if (_imageBytes != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(kRadiusField),
                    child: Image.memory(
                      _imageBytes!,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  decoration: fieldDecoration('안내 메시지'),
                  maxLines: 3,
                ),
              ],
            ),
          ),
        ),
            ],
          ),
        ),
        // 제출 버튼 — 항상 하단 고정으로 화면에 표시
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  style: primaryButtonStyle(),
                  onPressed: _submitting ? null : _submit,
                  child: Text(_submitting ? '생성 중...' : '초대장 만들기'),
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _message!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: kDanger, fontSize: 14),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
