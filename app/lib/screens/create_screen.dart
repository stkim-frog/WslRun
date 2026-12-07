import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../bgm.dart';
import '../e2ee.dart';
import '../image_crypto.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'detail_screen.dart';

/// 추가하기 탭 — 웹 생성 폼과 동일한 항목 (05_App_UX_Design §3.1)
class CreateInvitationScreen extends StatefulWidget {
  const CreateInvitationScreen({super.key, this.externalImageUrl, this.onExternalImageConsumed});

  /// AI 탭에서 선택해 넘겨준 장소 이미지 URL — 1회성으로 소비됨
  final String? externalImageUrl;
  final VoidCallback? onExternalImageConsumed;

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
  // 테마·사진 단계에도 표시되는 안내 메시지 입력란 — _description과 양방향 동기화
  final _descriptionTop = TextEditingController(text: _kDefaultGuide);
  // 분위기 키워드 — 테마와 함께 AI 안내 메시지 생성을 위한 입력란
  final _keyword = TextEditingController();
  Timer? _keywordDebounce;
  // AI가 자동 입력한 마지막 문구 — 사용자가 직접 수정했는지 판별용
  String _autoGreeting = '';
  DateTime? _eventAt;
  bool _dateError = false;
  XFile? _image;
  Uint8List? _imageBytes;
  // 사진 공개 범위 — Private(기본): E2EE+픽셀화 미리보기 / Public: 워터마크 공개 업로드
  bool _imagePrivate = true;
  // AI 갤러리에서 선택한 장소 이미지 — 파일 업로드가 있으면 업로드가 우선 적용
  String? _aiImageUrl;
  String? _appliedExternalUrl;
  // 사진 공개 범위 설명 말풍선 표시 여부
  bool _showPrivacyInfo = false;
  // 배경음악 — null이면 없음 (bgm.dart 카탈로그의 트랙 id)
  // _bgmAuto: 카테고리+키워드 자동 추천 활성 — 사용자가 직접 선택하면 해제
  String? _bgm;
  bool _bgmAuto = true;

  void _suggestBgm() {
    if (_bgmAuto) {
      setState(() => _bgm = suggestBgm('$_category ${_keyword.text}'));
    }
  }

  @override
  void initState() {
    super.initState();
    _applyExternal();
    _bgm = suggestBgm(_category);
    // 안내 메시지 두 입력란 동기화 — 한쪽 수정 시 다른 쪽 값/커서 그대로 반영
    void sync(TextEditingController from, TextEditingController to) {
      from.addListener(() {
        if (to.text != from.text) to.value = from.value;
      });
    }

    sync(_description, _descriptionTop);
    sync(_descriptionTop, _description);
    // 첫 단계 진입 시점부터 AI 인사말 생성 (카테고리 변경 시 디바운스 재생성)
    _loadGreetings();
  }

  @override
  void didUpdateWidget(covariant CreateInvitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _applyExternal();
  }

  void _applyExternal() {
    final url = widget.externalImageUrl;
    if (url == null || url == _appliedExternalUrl) return;
    _appliedExternalUrl = url;
    setState(() => _aiImageUrl = url);
    widget.onExternalImageConsumed?.call();
  }

  bool _submitting = false;
  String? _message;
  // 단계 — 0: 테마+사진 / 1: 정보 입력 / 2: 확인
  int _step = 0;

  // 모임 카테고리 — AI 인사말 추천의 기준
  static const _categories = [
    '🎄 크리스마스', '🍻 팀 회식', '🥂 연말 파티', '🎂 생일 축하', '🏃 동호회 모임',
    '🍱 소풍/피크닉', '⛺ 캠핑', '🥾 등산/트레킹', '🎬 영화 감상', '🎲 보드게임',
    '☕ 브런치/카페', '⚽ 운동/스포츠', '🎨 전시회/공연', '🏖️ 당일치기', '📚 독서모임',
  ];
  String _category = _categories.first;
  // 카테고리 → AI 이미지 생성용 화풍 매핑 (generate-image API theme 키)
  static const _categoryStyles = {
    '🎄 크리스마스': 'festive',
    '🍻 팀 회식': 'warm',
    '🥂 연말 파티': 'festive',
    '🎂 생일 축하': 'cute',
    '🏃 동호회 모임': 'modern',
    '🍱 소풍/피크닉': 'japanese',
    '⛺ 캠핑': 'vintage',
    '🥾 등산/트레킹': 'minimal',
    '🎬 영화 감상': 'line',
    '🎲 보드게임': 'cute',
    '☕ 브런치/카페': 'japanese',
    '⚽ 운동/스포츠': 'modern',
    '🎨 전시회/공연': 'oil',
    '🏖️ 당일치기': 'dreamy',
    '📚 독서모임': 'sketch',
  };
  // 카테고리별 AI 생성 일러스트 — 세션 내 URL 캐시
  final _categoryImages = <String, String>{};
  String? _categoryImageUrl;
  bool _categoryImageLoading = false;
  // 테마 칩 가로 스크롤바 컨트롤러
  final _catScroll = ScrollController();
  List<String> _aiGreetings = [];
  bool _greetingsLoading = false;
  int _greetingIndex = -1;
  String _greetingsFor = '';
  Timer? _greetingDebounce;

  @override
  void dispose() {
    for (final c in [
      _title,
      _capacity,
      _placeName,
      _placeAddress,
      _placeUrl,
      _description,
      _descriptionTop,
      _keyword,
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    _catScroll.dispose();
    _greetingDebounce?.cancel();
    _keywordDebounce?.cancel();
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
      builder: (_) => DateTimePickerDialog(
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
      // (AI 스튜디오 이미지 > 테마 일러스트 미리보기 순)
      imageUrl ??= _aiImageUrl ?? _categoryImageUrl;

      // 응답 E2EE 키쌍 — 공개키만 서버에 등록, 개인키는 이 기기에만 저장
      ResponseKeyPair? respKeyPair;
      try {
        respKeyPair = await generateResponseKeyPair();
      } catch (_) {
        respKeyPair = null;
      }

      final result = await client.rpc(
        'create_invitation_v5',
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
          'p_bgm': _bgm,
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
        _bgm = null;
        _dateError = false;
        _step = 0;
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

  /// 단계 표시기 — AI 탭 마법사와 동일 스타일
  Widget _buildStepIndicator() {
    final steps = ['모임', '정보입력', '확인'];
    Widget stepItem(int index) {
      final isActive = index == _step;
      final isDone = index < _step;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: isActive || isDone ? kYellowDark : Colors.grey.shade300,
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                color: kInk,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            steps[index],
            style: TextStyle(
              fontSize: 16,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              color: isActive ? kInk : kSubText,
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 4),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  color: _step >= i ? kYellowDark : kLine,
                ),
              ),
            stepItem(i),
          ],
        ],
      ),
    );
  }

  /// 카테고리 변경 — 0.5초 디바운스 후 AI 인사말 재생성
  void _onCategorySelected(String cat) {
    setState(() {
      _category = cat;
      // 테마 변경 시 미리보기는 해당 테마의 캐시 이미지로 교체 (없으면 숨김)
      _categoryImageUrl = _categoryImages[cat];
    });
    _suggestBgm();
    _greetingDebounce?.cancel();
    _greetingDebounce = Timer(const Duration(milliseconds: 500), _loadGreetings);
  }

  /// 분위기 키워드 입력 — 0.6초 디바운스 후 테마+키워드로 AI 인사말 생성
  void _onKeywordChanged(String _) {
    _keywordDebounce?.cancel();
    _keywordDebounce = Timer(const Duration(milliseconds: 600), () {
      _loadGreetings();
      _suggestBgm();
    });
  }

  /// AI 추천 인사말 — /api/generate-greeting (실패 시 기존 문구 유지)
  /// 키워드가 있으면 생성 결과를 안내 메시지란에 자동 입력
  Future<void> _loadGreetings() async {
    final cat = _category.replaceAll(RegExp(r'^[^\w가-힣]+'), '');
    final phrase = _keyword.text.trim();
    final dedupeKey = '$cat|$phrase';
    if (_greetingsFor == dedupeKey && _aiGreetings.isNotEmpty) return;
    _greetingsFor = dedupeKey;
    setState(() => _greetingsLoading = true);
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-greeting'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'category': cat,
          'style': '',
          'phrase': phrase,
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['greetings'] is List) {
        final list = (data['greetings'] as List).whereType<String>().toList();
        if (list.isNotEmpty) {
          setState(() {
            _aiGreetings = list;
            _greetingIndex = -1;
          });
          // 안내 메시지란에 자동 입력 — 기본 문구 또는 이전 AI 자동 입력값일 때만
          // 덮어씀 (사용자가 직접 수정한 문구는 보존)
          if (_description.text == _kDefaultGuide ||
              _description.text == _autoGreeting) {
            _autoGreeting = list.first;
            _description.text = list.first;
          }
        }
      }
    } catch (_) {
      // 실패 시 기본 안내 문구 유지
    } finally {
      if (mounted) setState(() => _greetingsLoading = false);
    }
  }

  /// 카테고리 테마에 맞는 AI 일러스트 생성 — /api/generate-image (세션 캐시)
  /// 사진 미첨부 시에만 미리보기로 표시됨. [force]면 캐시 무시하고 재생성
  Future<void> _loadCategoryImage({bool force = false}) async {
    final cat = _category.replaceAll(RegExp(r'^[^\w가-힣]+'), '');
    final key = _category;
    final cached = _categoryImages[key];
    if (!force && cached != null) {
      if (_categoryImageUrl != cached) {
        setState(() => _categoryImageUrl = cached);
      }
      return;
    }
    setState(() {
      _categoryImageLoading = true;
      if (!force) _categoryImageUrl = null;
    });
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-image'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'theme': _categoryStyles[_category] ?? 'warm',
          'phrase': cat,
          'category': cat,
          'fresh': force,
          'exclude': [
            if (_categoryImageUrl != null) _categoryImageUrl,
          ],
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['url'] is String) {
        final url = data['url'] as String;
        _categoryImages[key] = url;
        if (_category == key) setState(() => _categoryImageUrl = url);
      }
    } catch (_) {
      // 생성 실패 시 미리보기 없음
    } finally {
      if (mounted) setState(() => _categoryImageLoading = false);
    }
  }

  /// 다음 단계 — 정보 입력에서 넘어갈 때 필수값 검증
  void _next() {
    if (_step == 1) {
      final ok = _formKey.currentState!.validate();
      if (_eventAt == null) setState(() => _dateError = true);
      if (!ok || _eventAt == null) {
        _scrollToTop();
        return;
      }
      setState(() => _dateError = false);
    }
    // 정보 입력 진입 시 AI 인사말 생성
    if (_step == 0) _loadGreetings();
    setState(() => _step++);
  }

  /// AI 추천 인사말 카드 + 안내 메시지 입력란 — 테마·사진/정보 입력 단계 공용
  Widget _buildGreetingSection(TextEditingController descriptionCtrl) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '💬 안내 메시지',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _keyword,
            decoration: fieldDecoration(
              '인사말 키워드',
              hint: '예: 삼겹살, 불꽃놀이, 감성적인 밤',
            ),
            onChanged: _onKeywordChanged,
          ),
          const SizedBox(height: 10),
          Row(
          children: [
            const Text(
              '✨ AI 추천 인사말 (탭하여 적용)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            if (_greetingsLoading) ...[
              const SizedBox(width: 8),
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 4),
              const Text(
                'AI 생성 중',
                style: TextStyle(fontSize: 11, color: kSubText),
              ),
            ],
          ],
        ),
        if (_aiGreetings.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _aiGreetings.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final isSelected = _greetingIndex == idx;
                return GestureDetector(
                  onTap: () => setState(() {
                    _greetingIndex = idx;
                    descriptionCtrl.text = _aiGreetings[idx];
                  }),
                  child: Container(
                    width: 240,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFFFF8E7)
                          : kBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFFFFB703)
                            : kLine,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      _aiGreetings[idx],
                      style: const TextStyle(fontSize: 13, height: 1.35),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
          const SizedBox(height: 10),
          TextFormField(
            controller: descriptionCtrl,
            decoration: fieldDecoration(null),
            maxLines: 6,
            minLines: 4,
          ),
        ],
      ),
    );
  }

  /// 3단계 — 입력 내용 확인 카드
  Widget _buildConfirmCard() {
    Widget row(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              child: Text(
                label,
                style: const TextStyle(color: kSubText, fontSize: 13),
              ),
            ),
            Expanded(
              child: Text(
                value.isEmpty ? '-' : value,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }

    final hasUpload = _imageBytes != null;
    final hasAi = !hasUpload && _aiImageUrl != null;
    // 미리보기로 생성한 AI 일러스트 — 업로드/AI스튜디오 이미지 없을 때 표시·저장됨
    final hasIllust =
        !hasUpload && _aiImageUrl == null && _categoryImageUrl != null;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '📋 초대장 미리보기',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          if (hasUpload)
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusField),
              child: Image.memory(
                _imageBytes!,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            )
          else if (hasAi)
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusField),
              child: Image.network(
                _aiImageUrl!,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            )
          else if (hasIllust)
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusField),
              child: Image.network(
                _categoryImageUrl!,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          const SizedBox(height: 10),
          row('모임 이름', _title.text.trim()),
          row(
            '일시',
            _eventAt == null ? '' : formatEventAt(_eventAt!.toIso8601String()),
          ),
          row('정원', _capacity.text.trim()),
          row('장소', _placeName.text.trim()),
          row('주소', _placeAddress.text.trim()),
          row('링크', _placeUrl.text.trim()),
          row(
            '사진',
            hasUpload
                ? (_imagePrivate ? '🔒 비공개 (암호화)' : '공개')
                : hasAi
                    ? '✨ AI 이미지'
                    : hasIllust
                        ? '✨ AI 일러스트'
                        : '없음',
          ),
          const Divider(height: 20),
          Text(
            _description.text.trim().isEmpty ? '-' : _description.text.trim(),
            style: const TextStyle(fontSize: 13, color: kSubText, height: 1.4),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
        _buildStepIndicator(),
        // 폼 영역 — 길면 내부 스크롤
        Expanded(
          child: ListView(
            controller: _scroll,
            // 하단 고정 제출 버튼(~90px)과 안 겹치도록 충분한 하단 여백
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              // 폼 카드 — 하단 패딩 축소해 안내 메시지↔버튼 간격을 필드 간격(14)과 통일
              AppCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Step0 — 모임 카테고리 (AI 인사말 추천 기준)
                Visibility(
                  visible: _step == 0,
                  maintainState: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '🧩 어떤 모임인가요?',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 10),
                        // 3줄 가로 스크롤 그리드 — AI 초대장 테마 단계와 동일 배치/크기
                        SizedBox(
                          height: 136,
                          child: GridView.count(
                            controller: _catScroll,
                            scrollDirection: Axis.horizontal,
                            crossAxisCount: 3,
                            mainAxisExtent: 124,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            children: _categories.map((cat) {
                              final selected = _category == cat;
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: ChoiceChip(
                                  label: Text(cat),
                                  selected: selected,
                                  selectedColor: kYellow.withValues(
                                    alpha: 0.4,
                                  ),
                                  onSelected: (_) =>
                                      _onCategorySelected(cat),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Step1 — 정보 입력
                Visibility(
                  visible: _step == 1,
                  maintainState: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                // 배경음악 — 선택 사항 (상세 페이지에서 방문자가 재생) + 미리듣기
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _bgm,
                        decoration: fieldDecoration('배경음악 (선택)'),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('없음'),
                          ),
                          for (final t in bgmTracks)
                            DropdownMenuItem(
                              value: t.id,
                              child: Text('🎵 ${t.label}'),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _bgm = v;
                          _bgmAuto = false;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: BgmPreviewButton(trackId: _bgm),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                    ],
                  ),
                ),
                // Step0(계속) — 사진 업로드/미리보기/공개 범위
                Visibility(
                  visible: _step == 0,
                  maintainState: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                const Text(
                  '🖼️ 사진을 올려주세요 (선택)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 10),
                // 사진 공개 범위 — Private(기본) / Public 토글 + 설명 말풍선 (사진 업로드 전에도 표시)
                const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: true,
                              label: Text('비공개'),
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
                      ),
                      IconButton(
                        onPressed: () => setState(
                          () => _showPrivacyInfo = !_showPrivacyInfo,
                        ),
                        icon: Icon(
                          _showPrivacyInfo
                              ? Icons.info
                              : Icons.info_outline,
                          color: kSubText,
                        ),
                        tooltip: '공개 범위 설명',
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  // 설명 말풍선 — 두 처리 방식의 차이를 상세히 안내
                  if (_showPrivacyInfo)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kLine),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black12,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '🔒 비공개 (기본)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '사진이 기기에서 암호화되어 전송·저장됩니다. 초대장 링크를 아는 참석자만 복호화해서 볼 수 있고, 카카오톡 링크 미리보기에는 픽셀화+워터마크 또는 워터마크 중 선택한 별도 이미지가 노출됩니다. 서버와 관리자도 원본을 볼 수 없습니다.\n\n카카오톡으로 공유할 때 보낼 사진을 선택할 수 있습니다.\n1. 픽셀화+워터마크 — 안전하지만 흐릿합니다\n2. 워터마크 — 선명하지만 사진 원본에 가깝습니다',
                            style: TextStyle(
                              fontSize: 12,
                              color: kSubText,
                              height: 1.45,
                            ),
                          ),
                          SizedBox(height: 10),
                          Text(
                            '🌐 공개',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '사진이 워터마크가 적용된 공개 이미지로 업로드됩니다. 링크를 모르는 사람도 이미지 주소를 알면 볼 수 있고, 카카오톡 미리보기에도 실제 사진이 노출될 수 있습니다. 얼굴이나 계좌번호 등 민감한 정보가 담긴 사진은 비공개를 권장합니다.',
                            style: TextStyle(
                              fontSize: 12,
                              color: kSubText,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                // 사진 — 썸네일 프리뷰 포함
                OutlinedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(
                    Icons.photo_library_outlined,
                    color: kSubText,
                  ),
                  label: Text(
                    _image == null ? '사진' : '사진 변경',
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
                // 사진·AI스튜디오 이미지 미첨부 시 — AI 일러스트 미리보기 버튼 + 결과
                if (_imageBytes == null && _aiImageUrl == null) ...[
                  if (_categoryImageUrl != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(kRadiusField),
                      child: Image.network(
                        _categoryImageUrl!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '✨ 테마에 맞게 AI가 생성한 일러스트입니다. 사진을 올리면 업로드한 사진이 우선합니다.',
                      style: TextStyle(color: kSubText, fontSize: 12),
                    ),
                  ],
                  if (_categoryImageLoading && _categoryImageUrl == null) ...[
                    const SizedBox(height: 10),
                    Container(
                      height: 140,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: kBg,
                        borderRadius: BorderRadius.circular(kRadiusField),
                        border: Border.all(color: kLine),
                      ),
                      child: const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'AI 일러스트 생성 중',
                              style: TextStyle(color: kSubText, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  // AI 일러스트 미리보기 — 탭하면 선택한 테마로 생성 (사진 첨부 시 숨김)
                  OutlinedButton.icon(
                    onPressed: _categoryImageLoading
                        ? null
                        : () => _loadCategoryImage(
                            force: _categoryImageUrl != null,
                          ),
                    icon: const Icon(
                      Icons.auto_awesome,
                      color: kSubText,
                      size: 18,
                    ),
                    label: Text(
                      _categoryImageLoading
                          ? 'AI 일러스트 생성 중…'
                          : _categoryImageUrl != null
                          ? 'AI 일러스트 다시 생성'
                          : 'AI 일러스트 미리보기',
                      style: const TextStyle(color: kText, fontSize: 15),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      alignment: Alignment.centerLeft,
                      side: const BorderSide(color: kLine),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(kRadiusField),
                      ),
                    ),
                  ),
                ],
                if (_aiImageUrl != null && _imageBytes == null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(kRadiusField),
                    child: Image.network(
                      _aiImageUrl!,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '✨ AI 스튜디오에서 선택한 이미지가 적용됩니다. 사진을 업로드하면 업로드한 사진이 우선합니다.',
                    style: TextStyle(color: kSubText, fontSize: 12),
                  ),
                ],
                // 사진 미첨부 시 AI 일러스트 활용 안내
                if (_imageBytes == null) ...[
                  const SizedBox(height: 8),
                  const Text(
                    '사진을 올리지 않으시면 AI 일러스트 사진을 활용하세요.',
                    style: TextStyle(color: kSubText, fontSize: 12),
                  ),
                ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Step0(계속) — AI 추천 인사말 + 안내 메시지 (테마·사진 단계)
                Visibility(
                  visible: _step == 0,
                  maintainState: true,
                  child: _buildGreetingSection(_descriptionTop),
                ),
                const SizedBox(height: 14),
                // Step1 — AI 추천 인사말 + 안내 메시지
                Visibility(
                  visible: _step == 1,
                  maintainState: true,
                  child: _buildGreetingSection(_description),
                ),
                const SizedBox(height: 14),
                // Step2 — 확인
                Visibility(
                  visible: _step == 2,
                  maintainState: true,
                  child: _buildConfirmCard(),
                ),
              ],
            ),
          ),
        ),
            ],
          ),
        ),
        // 하단 버튼 — 단계별 이전/다음, 마지막 단계에서 제출
        // SafeArea가 시스템 내비게이션 바 영역을 비우고, 추가 여백으로 겹침 방지
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_step < 2)
                  Row(
                    children: [
                      if (_step > 0)
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setState(() => _step--),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: const Text('이전'),
                          ),
                        ),
                      if (_step > 0) const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: primaryButtonStyle(),
                          onPressed: _next,
                          child: Text(
                            _step == 0 ? '다음: 정보입력' : '다음: 확인',
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _submitting
                              ? null
                              : () => setState(() => _step--),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('수정'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: primaryButtonStyle(),
                          onPressed: _submitting ? null : _submit,
                          child: Text(
                            _submitting ? '생성 중...' : '만들기',
                          ),
                        ),
                      ),
                    ],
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
      ),
    );
  }
}

/// 일시 선택 단일 팝업 — 월력 + 시간 선택을 한 화면에 (웹 datetime-local 대응)
class DateTimePickerDialog extends StatefulWidget {
  const DateTimePickerDialog({
    super.key,
    required this.initial,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime initial;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<DateTimePickerDialog> createState() => DateTimePickerDialogState();
}

class DateTimePickerDialogState extends State<DateTimePickerDialog> {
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
