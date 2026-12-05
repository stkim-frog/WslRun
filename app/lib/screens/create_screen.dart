import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  // 안내 메시지 기본 문구 — 수정 가능 (사용자 제공 템플릿)
  static const _kDefaultGuide =
      '소중한 사람들과 따뜻한 시간 나누고 싶어 작은 자리를 준비했습니다.\n'
      '맛있는 음식과 즐거운 이야기가 가득한 밤, 가벼운 마음으로 오셔서 함께 즐겨주세요!';
  final _description = TextEditingController(text: _kDefaultGuide);
  DateTime? _eventAt;
  bool _dateError = false;
  XFile? _image;
  Uint8List? _imageBytes;
  // 사진 공개 범위 — Private(기본): E2EE+픽셀화 미리보기 / Public: 워터마크 공개 업로드
  bool _imagePrivate = true;
  // AI 생성 장소 이미지 — 파일 업로드가 있으면 업로드가 우선 적용
  String? _aiImageUrl;
  bool _aiGenerating = false;
  String? _aiError;
  String _aiTheme = 'warm';
  final _aiPhrase = TextEditingController();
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
      _aiPhrase,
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

  /// 일시 선택 — 날짜+시간을 한 화면에서 고르는 단일 팝업 (웹 datetime-local과 동일 UX)
  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _DateTimePickerDialog(
        initial: _eventAt ?? now.add(const Duration(days: 1)),
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: now.add(const Duration(days: 365)),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _eventAt = picked;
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

  /// AI 장소 이미지 생성 — /api/generate-image (Gemini) → public URL
  Future<void> _generateAiImage() async {
    setState(() {
      _aiGenerating = true;
      _aiError = null;
    });
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-image'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'theme': _aiTheme,
          'phrase': _aiPhrase.text.trim(),
          'title': _title.text.trim(),
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['url'] is String) {
        setState(() => _aiImageUrl = data['url'] as String);
      } else {
        setState(() => _aiError = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _aiError = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.');
      }
    } finally {
      if (mounted) setState(() => _aiGenerating = false);
    }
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
      // AI 생성 이미지 — 업로드 사진이 없을 때만 적용
      if (imageUrl == null && _aiImageUrl != null) {
        imageUrl = _aiImageUrl;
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
      // (상세 화면의 인사말 복사 카드/목록 표시가 즉시 동작하도록 await)
      await recordRegistryVisit(slug, _title.text.trim(), role: 'made');
      // 관리자 토큰 자동 인증용 — RPC가 반환한 토큰을 기기에 저장
      // (관리자 화면의 prefKey 'wslrun_admin_app:{ref}' 규칙과 동일)
      final adminToken = result['admin_token'] as String?;
      if (adminToken != null && adminToken.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('wslrun_admin_app:$slug', adminToken);
      }
      if (!mounted) return;
      // 생성 성공 시 폼 초기화 — 탭 복귀 시 이전 입력값이 남지 않도록
      _title.clear();
      _capacity.clear();
      _placeName.clear();
      _placeAddress.clear();
      _placeUrl.clear();
      _description.text = _kDefaultGuide;
      setState(() {
        _eventAt = null;
        _image = null;
        _imageBytes = null;
        _imagePrivate = true;
        _aiImageUrl = null;
        _aiPhrase.clear();
        _aiError = null;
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
            // 하단 고정 제출 버튼(~90px)과 안 겹치도록 충분한 하단 여백
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
            children: [
              // 폼 카드 — 하단 패딩 축소해 안내 메시지↔버튼 간격을 필드 간격(14)과 통일
              AppCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 브랜드 — 회색 pill 탭 형태, 모임 이름과의 간격은 필드 간격(14)과 동일
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: kLine,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '안심 모바일 초대장',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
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
                  decoration: fieldDecoration(
                    '주소',
                    helper: '입력한 주소는 카카오지도와 자동링크 됩니다',
                  ),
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
                // AI 장소 이미지 생성 — 테마 + 문구, 업로드 사진이 있으면 업로드 우선
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: kLine),
                    borderRadius: BorderRadius.circular(kRadiusField),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        '✨ AI로 장소 이미지 만들기',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kSubText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              initialValue: _aiTheme,
                              decoration: fieldDecoration(null),
                              items: const [
                                DropdownMenuItem(
                                  value: 'warm',
                                  child: Text('따뜻한 모임'),
                                ),
                                DropdownMenuItem(
                                  value: 'minimal',
                                  child: Text('미니멀'),
                                ),
                                DropdownMenuItem(
                                  value: 'festive',
                                  child: Text('화려한 축제'),
                                ),
                                DropdownMenuItem(
                                  value: 'dreamy',
                                  child: Text('감성적인'),
                                ),
                                DropdownMenuItem(
                                  value: 'modern',
                                  child: Text('모던한 모임'),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _aiTheme = v ?? 'warm'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _aiPhrase,
                              decoration: fieldDecoration(
                                null,
                                hint: '분위기/장면 (선택)',
                              ),
                              maxLength: 100,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _aiGenerating ? null : _generateAiImage,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          side: const BorderSide(color: kLine),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(kRadiusField),
                          ),
                        ),
                        child: Text(
                          _aiGenerating ? '생성 중... (10~30초)' : 'AI 이미지 생성',
                          style: const TextStyle(color: kText, fontSize: 14),
                        ),
                      ),
                      if (_aiError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _aiError!,
                            style: const TextStyle(
                              color: kDanger,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      if (_aiImageUrl != null) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(kRadiusField),
                          child: Image.network(
                            _aiImageUrl!,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox(
                              height: 60,
                              child: Center(
                                child: Text(
                                  '미리보기를 불러올 수 없습니다',
                                  style: TextStyle(
                                    color: kSubText,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () =>
                                setState(() => _aiImageUrl = null),
                            child: const Text(
                              '사용 안 함',
                              style: TextStyle(fontSize: 12, color: kSubText),
                            ),
                          ),
                        ),
                        const Text(
                          '사진을 업로드하면 업로드한 사진이 우선 적용됩니다.',
                          style: TextStyle(color: kSubText, fontSize: 11),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  decoration: fieldDecoration(null),
                  maxLines: 6,
                  minLines: 4,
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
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

/// 일시 선택 단일 팝업 — 월력 + 시간 선택을 한 화면에 (웹 datetime-local 대응)
class _DateTimePickerDialog extends StatefulWidget {
  const _DateTimePickerDialog({
    required this.initial,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime initial;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_DateTimePickerDialog> createState() => _DateTimePickerDialogState();
}

class _DateTimePickerDialogState extends State<_DateTimePickerDialog> {
  static const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  late DateTime _selected;
  late DateTime _viewMonth;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
    _viewMonth = DateTime(_selected.year, _selected.month);
  }

  bool _isSelectable(DateTime d) =>
      !d.isBefore(widget.firstDate) && !d.isAfter(widget.lastDate);

  void _shiftMonth(int delta) {
    setState(() {
      _viewMonth = DateTime(_viewMonth.year, _viewMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final year = _viewMonth.year;
    final month = _viewMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    // 첫째 날의 요일 (일=0)
    final leading = DateTime(year, month, 1).weekday % 7;
    final canPrev = DateTime(year, month).isAfter(
      DateTime(widget.firstDate.year, widget.firstDate.month),
    );
    final canNext = DateTime(year, month + 1).isBefore(
      DateTime(widget.lastDate.year, widget.lastDate.month + 1),
    );

    return AlertDialog(
      backgroundColor: kCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      actionsPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      title: Row(
        children: [
          Expanded(
            child: Text(
              '$_viewMonth년 ${_viewMonth.month}월',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: canPrev ? () => _shiftMonth(-1) : null,
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: canNext ? () => _shiftMonth(1) : null,
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 요일 헤더
            Row(
              children: [
                for (final w in _weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: w == '일'
                              ? kDanger
                              : w == '토'
                                  ? Colors.blue.shade700
                                  : kSubText,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // 날짜 그리드
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1,
              ),
              itemCount: leading + daysInMonth,
              itemBuilder: (context, i) {
                if (i < leading) return const SizedBox.shrink();
                final day = i - leading + 1;
                final date = DateTime(year, month, day);
                final selectable = _isSelectable(date);
                final isSel = _selected.year == year &&
                    _selected.month == month &&
                    _selected.day == day;
                final isToday = DateTime.now().year == year &&
                    DateTime.now().month == month &&
                    DateTime.now().day == day;
                return InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: selectable
                      ? () => setState(() => _selected = DateTime(
                            year,
                            month,
                            day,
                            _selected.hour,
                            _selected.minute,
                          ))
                      : null,
                  child: Container(
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: isSel
                          ? kInk
                          : isToday
                              ? kYellow.withValues(alpha: 0.35)
                              : null,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '$day',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                          color: !selectable
                              ? kSubText.withValues(alpha: 0.4)
                              : isSel
                                  ? Colors.white
                                  : kText,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            // 시간 선택
            Row(
              children: [
                const Text('시간', style: TextStyle(fontSize: 13, color: kSubText)),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _selected.hour,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (var h = 0; h < 24; h++)
                        DropdownMenuItem(
                          value: h,
                          child: Text('$h시', style: const TextStyle(fontSize: 14)),
                        ),
                    ],
                    onChanged: (h) => setState(() => _selected = DateTime(
                          _selected.year,
                          _selected.month,
                          _selected.day,
                          h ?? _selected.hour,
                          _selected.minute,
                        )),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _selected.minute,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (var m = 0; m < 60; m++)
                        DropdownMenuItem(
                          value: m,
                          child: Text('${m.toString().padLeft(2, '0')}분',
                              style: const TextStyle(fontSize: 14)),
                        ),
                    ],
                    onChanged: (m) => setState(() => _selected = DateTime(
                          _selected.year,
                          _selected.month,
                          _selected.day,
                          _selected.hour,
                          m ?? _selected.minute,
                        )),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: kInk,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(context).pop(_selected),
          child: const Text('확인'),
        ),
      ],
    );
  }
}
