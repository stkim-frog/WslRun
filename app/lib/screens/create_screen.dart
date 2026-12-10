import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../bgm.dart';
import '../category_chip_grid.dart';
import '../e2ee.dart';
import '../image_crypto.dart';
import '../image_upload.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'detail_screen.dart';
import 'pixabay_search_screen.dart';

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
  // 사용자가 안내 메시지를 직접 수정했는지 — true면 AI 자동 입력 차단 (수정 내용 보존)
  bool _descTouched = false;
  DateTime? _eventAt;
  bool _dateError = false;
  XFile? _image;
  Uint8List? _imageBytes;
  // 사진 공개 범위 — Private(기본): E2EE+픽셀화 미리보기 / Public: 워터마크 공개 업로드
  bool _imagePrivate = true;
  // 사진 소스 탭 — upload(직접 업로드) / pixabay(실사 사진 검색) — 웹 create-wizard와 동일
  String _photoSource = 'upload';
  // AI 갤러리에서 선택한 장소 이미지 — 파일 업로드가 있으면 업로드가 우선 적용
  String? _aiImageUrl;
  String? _appliedExternalUrl;
  // AI 사진 추천 — 테마+분위기(context)로 Pixabay 후보 추천 (직접 만들기 전용)
  final _photoContext = TextEditingController();
  Timer? _suggestDebounce;
  List<Map<String, dynamic>> _suggestions = const [];
  bool _suggestLoading = false;
  int? _pickedSuggestId;
  // 추천 사진 탭 시 박스 아래에 표시하는 확대 미리보기 URL
  String? _suggestPreviewUrl;
  // 추천 사진 선택 시 R2에 업로드된 공개 URL — 제출 시 _aiImageUrl 다음 순위
  String? _pixabayImageUrl;
  // 사진 공개 범위 설명 말풍선 표시 여부
  bool _showPrivacyInfo = false;
  // AI 원클릭 작성 — 한 줄 설명 → 초대장 폼 프리필
  final _composeInput = TextEditingController();
  bool _composeLoading = false;
  String? _composeMsg;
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
    // 첫 단계 진입 시점부터 AI 인사말 + AI 사진 추천 생성
    _loadGreetings();
    _loadSuggestions();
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

  /// AI 원클릭 작성 — 한 줄 입력을 /api/ai-compose로 구조화 → 폼 프리필 후 정보입력 단계로
  Future<void> _runCompose() async {
    final text = _composeInput.text.trim();
    if (text.isEmpty || _composeLoading) return;
    setState(() {
      _composeLoading = true;
      _composeMsg = null;
    });
    try {
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/ai-compose'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'text': text, 'kind': 'invitation'}),
          )
          .timeout(const Duration(seconds: 60));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final v = data['data'] as Map<String, dynamic>?;
      final desc = v?['description'] as String?;
      if (data['ok'] != true || v == null || desc == null) {
        setState(() => _composeMsg = 'AI 작성에 실패했습니다. 다시 시도해주세요.');
        return;
      }
      setState(() {
        final cat = v['category'] as String?;
        if (cat != null && _categories.contains(cat)) _category = cat;
        final pc = v['photo_context'] as String?;
        if (pc != null && pc.isNotEmpty) _photoContext.text = pc;
        // AI가 채운 인사말은 사용자 수정으로 간주 — 자동 덮어쓰기 차단
        _descTouched = true;
        _description.text = desc;
        _title.text = (v['title'] as String?) ?? '';
        final cap = v['capacity'];
        _capacity.text = cap == null ? '' : '$cap';
        _placeName.text = (v['place_name'] as String?) ?? '';
        _placeAddress.text = (v['place_address'] as String?) ?? '';
        final ev = v['event_at'] as String?;
        _eventAt = ev == null ? null : DateTime.tryParse(ev);
        _dateError = false;
        _composeMsg = '✨ AI가 내용을 채웠습니다 — 잘못된 부분은 수정해주세요.';
        _step = 1;
      });
      _loadSuggestions(); // photo context 변경 → 추천 갱신
    } catch (_) {
      if (mounted) {
        setState(() => _composeMsg = '네트워크 오류로 AI 작성에 실패했습니다.');
      }
    } finally {
      if (mounted) setState(() => _composeLoading = false);
    }
  }

  /// 첨부된 이미지 유무 — 업로드 사진/AI 갤러리/Pixabay 추천 중 하나
  bool get _hasImage =>
      _image != null || _aiImageUrl != null || _pixabayImageUrl != null;

  /// 만들기 버튼 — 사진/일러스트가 없으면 확인 팝업 후 제출
  void _onCreate() {
    if (_hasImage) {
      _submit();
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          '사진/일러스트 없음',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          '사진 또는 일러스트 없이 만들면 카카오톡으로 공유할 때 기본 이미지가 함께 전송됩니다.\n\n사진 첨부 없이 만들겠습니까?',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            style: primaryButtonStyle(),
            onPressed: () {
              Navigator.pop(ctx);
              _submit();
            },
            child: const Text('사진 없이 만들기'),
          ),
        ],
      ),
    );
  }
  // 단계 — 0: 테마+사진 / 1: 정보 입력 / 2: 확인
  int _step = 0;

  // 모임 카테고리 — AI 인사말 추천의 기준
  static const _categories = [
    '🎄 크리스마스', '🍻 팀 회식', '🥂 연말 파티', '🎂 생일 축하', '🏃 동호회 모임',
    '🍱 소풍/피크닉', '⛺ 캠핑', '🥾 등산/트레킹', '🎬 영화 감상', '🎲 보드게임',
    '☕ 브런치/카페', '⚽ 운동/스포츠', '🎨 전시회/공연', '🏖️ 당일치기', '📚 독서모임',
    '💍 결혼식/청첩장', '👶 돌잔치/회혼잔치', '🎓 입학/졸업식',
    '🎊 개업/기념식', '💐 기념일 파티',
    '✨ 기타',
  ];
  String _category = _categories.first;
  // 카테고리 → AI 이미지 생성용 화풍 매핑은 AI 스튜디오(ai_image_screen)에서 관리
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
      _photoContext,
      _composeInput,
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    _catScroll.dispose();
    _greetingDebounce?.cancel();
    _keywordDebounce?.cancel();
    _suggestDebounce?.cancel();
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
      // 직접 사진 선택 = 첨부 사진 교체 — AI 추천 선택 해제
      _pixabayImageUrl = null;
      _pickedSuggestId = null;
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
            // Private — 미리보기(공개) + 암호문 업로드, 키는 이 기기에만 저장
            final prev = await uploadImageBytes(
              'preview',
              processed.previewBytes,
              'image/jpeg',
            );
            final enc = await uploadImageBytes(
              'enc',
              processed.encBytes,
              'application/octet-stream',
            );
            if (prev == null ||
                prev.url.isEmpty ||
                enc == null ||
                enc.path.isEmpty) {
              throw StateError('upload failed');
            }
            imageUrl = prev.url;
            imageEncPath = enc.path;
            imageKey = processed.keyB64;
          } else {
            // Public — 워터마크된 풀사이즈 JPEG를 공개 업로드
            final pub = await uploadImageBytes(
              'public',
              processed.fullBytes,
              'image/jpeg',
            );
            if (pub == null || pub.url.isEmpty) {
              throw StateError('upload failed');
            }
            imageUrl = pub.url;
          }
        } catch (_) {
          // E2EE 처리 실패 시 원본 그대로 공개 업로드 폴백
          final bytes = _imageBytes!;
          final isPng =
              bytes.length > 8 &&
              bytes[0] == 0x89 &&
              bytes[1] == 0x50 &&
              bytes[2] == 0x4E &&
              bytes[3] == 0x47;
          final mime = isPng ? 'image/png' : 'image/jpeg';
          final up = await uploadImageBytes('public', bytes, mime);
          if (up != null && up.url.isNotEmpty) imageUrl = up.url;
        }
      }
      // AI 생성 이미지 — 업로드 사진이 없을 때만 적용
      // (AI 스튜디오 이미지 > AI 사진 추천 Pixabay 순)
      imageUrl ??= _aiImageUrl ?? _pixabayImageUrl;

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
        _descTouched = false;
        _autoGreeting = '';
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
    setState(() => _category = cat);
    _suggestBgm();
    _greetingDebounce?.cancel();
    _greetingDebounce = Timer(const Duration(milliseconds: 500), _loadGreetings);
    _onPhotoContextChanged('');
  }

  /// 분위기(context) 입력 — 0.8초 디바운스 후 테마+분위기로 Pixabay 사진 재추천
  void _onPhotoContextChanged(String _) {
    _suggestDebounce?.cancel();
    _suggestDebounce = Timer(const Duration(milliseconds: 800), _loadSuggestions);
  }

  /// AI 사진 추천 — /api/pixabay-suggest (실패 시 기존 추천 유지)
  Future<void> _loadSuggestions() async {
    setState(() => _suggestLoading = true);
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/pixabay-suggest'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'category': _category,
          'context': _photoContext.text.trim(),
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['photos'] is List) {
        setState(() {
          _suggestions = List<Map<String, dynamic>>.from(
            (data['photos'] as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          _suggestPreviewUrl = null;
        });
      }
    } catch (_) {
      // 추천 실패 시 기존 목록 유지
    } finally {
      if (mounted) setState(() => _suggestLoading = false);
    }
  }

  /// 추천 사진 선택 — full URL 다운로드 → R2 공개 업로드 → 초대장 이미지로 사용
  Future<void> _pickSuggestion(Map<String, dynamic> photo) async {
    final id = photo['id'] as num?;
    final full = photo['full'] as String? ?? '';
    if (full.isEmpty) return;
    setState(() {
      _pickedSuggestId = id?.toInt();
      _suggestPreviewUrl = full;
      _pixabayImageUrl = null;
      // 추천 사진 선택 = 첨부 사진 교체 — 로컬 업로드/AI 스튜디오 이미지 해제
      _image = null;
      _imageBytes = null;
      _aiImageUrl = null;
    });
    try {
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(full));
      final res = await req.close().timeout(const Duration(seconds: 30));
      final bytes = await consolidateHttpClientResponseBytes(res);
      client.close();
      final up = await uploadImageBytes('public', bytes, 'image/jpeg');
      if (!mounted) return;
      if (up != null && up.url.isNotEmpty) {
        setState(() => _pixabayImageUrl = up.url);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('사진을 가져오지 못했습니다.')),
        );
      }
    }
  }

  /// Pixabay 검색 화면에서 선택한 사진 — full URL 다운로드 → 공개 업로드 (추천 사진과 동일 경로)
  Future<void> _openPixabaySearch() async {
    final photo = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const PixabaySearchScreen()),
    );
    if (photo != null && mounted) {
      await _pickSuggestion(photo);
    }
  }

  /// 사진 소스 탭 버튼 — 선택 시 흰색 배경 + 그림자 (웹 탭 스타일과 동일 개념)
  Widget _photoSourceTab(String value, String label) {
    final sel = _photoSource == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _photoSource = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: sel ? kCard : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: sel
                ? const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: sel ? kText : kSubText,
            ),
          ),
        ),
      ),
    );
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
          // 안내 메시지란에 자동 입력 — 확인 단계(_step<2)가 아니고 사용자가
          // 직접 수정하지 않았으며 기본 문구/이전 AI 자동 입력값일 때만 덮어씀
          if (_step < 2 &&
              !_descTouched &&
              (_description.text == _kDefaultGuide ||
                  _description.text == _autoGreeting)) {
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
            onChanged: (_) => _descTouched = true,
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
    final hasPixabay =
        !hasUpload && _aiImageUrl == null && _pixabayImageUrl != null;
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
          else if (hasPixabay)
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusField),
              child: Image.network(
                _pixabayImageUrl!,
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
                    : hasPixabay
                        ? '🖼️ Pixabay 사진'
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
                // Step0 — AI 원클릭 작성 (한 줄 설명 → 폼 프리필)
                Visibility(
                  visible: _step == 0,
                  maintainState: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kYellow.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kYellow.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '✨ 한 줄로 만들기',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          '모임을 한 줄로 적으면 AI가 제목·일시·장소·인사말을 채워드립니다',
                          style: TextStyle(fontSize: 11, color: kSubText),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _composeInput,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _runCompose(),
                                decoration: fieldDecoration(
                                  null,
                                  hint:
                                      '예: 다음 주 토요일 저녁 강남에서 회사 동료 10명 회식',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _composeLoading ? null : _runCompose,
                              style: FilledButton.styleFrom(
                                backgroundColor: kYellow,
                                foregroundColor: kInk,
                                minimumSize: const Size(64, 48),
                              ),
                              child: Text(
                                _composeLoading ? '작성 중…' : 'AI 작성',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        if (_composeMsg != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              _composeMsg!,
                              style: const TextStyle(
                                fontSize: 11,
                                color: kSubText,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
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
                        // 웹과 동일 배치 — 3개 세로 컬럼 가로 스크롤, 96px 알약 칩
                        CategoryChipGrid(
                          controller: _catScroll,
                          categories: _categories,
                          selected: _category,
                          onSelected: _onCategorySelected,
                        ),
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            '‹ 좌우로 밀어 전체 테마 보기 ›',
                            style: TextStyle(fontSize: 11, color: kSubText),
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
                if (_composeMsg != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: kYellow.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _composeMsg!,
                      style: const TextStyle(fontSize: 11, color: kSubText),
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
                          for (final g in bgmTracksByGenre()) ...[
                            DropdownMenuItem<String>(
                              enabled: false,
                              value: '__genre__${g.genre}',
                              child: Text(
                                '— ${g.label} —',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            for (final t in g.tracks)
                              DropdownMenuItem(
                                value: t.id,
                                child: Text('🎵 ${t.label}'),
                              ),
                          ],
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
                // ✨ AI 사진 추천 — 테마+분위기 기반 Pixabay 후보 (수동 업로드보다 상단)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kYellow.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '🤖 조금 기다리면 AI가 사진을 추천해요',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: kText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _photoContext,
                        onChanged: _onPhotoContextChanged,
                        decoration: fieldDecoration(
                          null,
                          hint:
                              '분위기·원하는 사진 (예: 생일잔치, 축하파티)',
                        ),
                      ),
                      if (_suggestLoading && _suggestions.isEmpty) ...[
                        const SizedBox(height: 6),
                        const Text(
                          '테마와 분위기에 맞는 사진을 고르는 중…',
                          style: TextStyle(fontSize: 11, color: kSubText),
                        ),
                      ],
                      if (_suggestions.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _suggestions.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 6),
                            itemBuilder: (context, i) {
                              final p = _suggestions[i];
                              final id = (p['id'] as num?)?.toInt();
                              final thumb = p['thumb'] as String? ?? '';
                              final picked = _pickedSuggestId == id;
                              return GestureDetector(
                                onTap: () => _pickSuggestion(p),
                                child: Container(
                                  width: 68,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: picked
                                          ? kYellow
                                          : Colors.transparent,
                                      width: 2.5,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (thumb.isNotEmpty)
                                        Image.network(
                                          thumb,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              Container(
                                            color: kBg,
                                            child: const Icon(
                                              Icons.image_outlined,
                                              color: kSubText,
                                              size: 20,
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          color: kBg,
                                          child: const Icon(
                                            Icons.image_outlined,
                                            color: kSubText,
                                            size: 20,
                                          ),
                                        ),
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          color: Colors.black54,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 2,
                                          ),
                                          child: const Text(
                                            '사용',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 9,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                      // 추천 사진 탭 시 확대 미리보기 — 박스 아래에 큰 이미지 표시
                      if (_suggestPreviewUrl != null) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            _suggestPreviewUrl!,
                            height: 180,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      const Text(
                        '입력할 때마다 테마에 맞는 실사 사진을 다시 추천합니다. 사진을 탭하면 첨부됩니다.',
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.4,
                          color: kSubText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // 사진 — 썸네일 프리뷰 포함, 소스 탭(내 사진/Pixabay) 구조 (웹과 동일)
                const Text(
                  '🖼️ 개인사진을 올려주세요 (선택)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 10),
                // 사진 소스 탭 — 내 사진 / Pixabay
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: kBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      _photoSourceTab('upload', '📷 내 사진'),
                      _photoSourceTab('pixabay', '🖼️ Pixabay'),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (_photoSource == 'upload') ...[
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
                // 사진 공개 범위 — 직접 업로드한 사진에만 적용 (AI 추천/Pixabay는 항상 공개)
                const SizedBox(height: 12),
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
                            '직접 올린 사진이 기기에서 암호화되어 전송·저장됩니다. 초대장 링크를 아는 참석자만 복호화해서 볼 수 있고, 카카오톡 링크 미리보기에는 픽셀화+워터마크 또는 워터마크 중 선택한 별도 이미지가 노출됩니다. 서버와 관리자도 원본을 볼 수 없습니다.\n\n카카오톡으로 공유할 때 보낼 사진을 선택할 수 있습니다.\n1. 픽셀화+워터마크 — 안전하지만 흐릿합니다\n2. 워터마크 — 선명하지만 사진 원본에 가깝습니다',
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
                            '직접 올린 사진이 워터마크가 적용된 공개 이미지로 업로드됩니다. 링크를 모르는 사람도 이미지 주소를 알면 볼 수 있고, 카카오톡 미리보기에도 실제 사진이 노출될 수 있습니다. 얼굴이나 계좌번호 등 민감한 정보가 담긴 사진은 비공개를 권장합니다.',
                            style: TextStyle(
                              fontSize: 12,
                              color: kSubText,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                ] else ...[
                  // 🖼️ Pixabay 탭 — 실사 사진 검색/첨부 (웹 PixabayPicker와 동일, 공개 업로드)
                  OutlinedButton.icon(
                    onPressed: _openPixabaySearch,
                    icon: const Icon(
                      Icons.photo_library_outlined,
                      color: kSubText,
                    ),
                    label: const Text(
                      'Pixabay에서 사진 찾기',
                      style: TextStyle(color: kText, fontSize: 15),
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
                  if (_pixabayImageUrl != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(kRadiusField),
                      child: Image.network(
                        _pixabayImageUrl!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '🖼️ Pixabay 사진이 첨부되었습니다. 공개 이미지로 업로드됩니다.',
                      style: TextStyle(color: kSubText, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 6),
                  const Text(
                    'Pixabay 사진은 누구나 쓸 수 있는 무료 스톡 이미지라 암호화 없이 공개 이미지로 저장됩니다.',
                    style: TextStyle(color: kSubText, fontSize: 11.5, height: 1.4),
                  ),
                ],
                // AI 일러스트 생성은 AI 스튜디오(/ai) 전용 — 탭과 무관하게 표시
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
                // 사진 미첨부 시 안내 — AI 일러스트는 이 화면에서 제공하지 않으므로 중립 문구
                if (_imageBytes == null &&
                    _aiImageUrl == null &&
                    _pixabayImageUrl == null) ...[
                  const SizedBox(height: 8),
                  const Text(
                    '사진 없이도 초대장을 만들 수 있습니다.',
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
                // Step2 — 확인 (미리보기는 확인 단계에서만 표시)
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
                          onPressed: _submitting ? null : _onCreate,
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
