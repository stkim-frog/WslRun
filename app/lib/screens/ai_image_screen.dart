import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'create_screen.dart' show DateTimePickerDialog;
import 'detail_screen.dart';

/// AI 초대장 만들기 탭 — 3단계 마법사 (99_Template/AI.모바일 화면 시안)
/// Step1 테마·화풍 선택 → Step2 AI 인사말·일시·정원·장소 입력 →
/// Step3 AI 시안 선택 → E2EE 초대장 생성 후 상세 화면으로 이동
class AiImageScreen extends StatefulWidget {
  const AiImageScreen({super.key});

  @override
  State<AiImageScreen> createState() => _AiImageScreenState();
}

class _AiImageScreenState extends State<AiImageScreen> {
  static const _bucket = 'place-images';
  static const _aiPrefix = 'ai/';

  // Step1 — 모임 종류 칩 + 화풍(테마) 2열 그리드
  static const _categories = [
    '🎄 크리스마스', '🍻 팀 회식', '🥂 연말 파티', '🎂 생일 축하', '🏃 동호회 모임',
    '🍱 소풍/피크닉', '⛺ 캠핑', '🥾 등산/트레킹', '🎬 영화 감상', '🎲 보드게임',
    '☕ 브런치/카페', '⚽ 운동/스포츠', '🎨 전시회/공연', '🏖️ 당일치기', '📚 독서모임',
  ];
  static const _styles = {
    'warm': '따뜻한 일러스트',
    'minimal': '미니멀 플랫',
    'dreamy': '감성 수채화',
    'modern': '모던 지오메트릭',
    'festive': '화려한 축제',
    'vintage': '빈티지 포스터',
    'japanese': '일본풍 일러스트',
    'oil': '유화풍',
    'line': '라인 아트',
    'cute': '귀여운 캐릭터',
    'neon': '네온 사이버',
    'clay': '클레이 공예',
    'pixel': '픽셀 아트',
    'sketch': '연필 스케치',
    'pop': '팝아트',
    'blueprint': '블루프린트',
    'webtoon': '만화풍',
    'render3d': '3D 일러스트',
    'papercut': '페이퍼컷',
    'chalk': '칠판 아트',
  };

  // 카테고리별 추천 화풍 — 추천 목록을 먼저 보여주고 전체 화풍도 선택 가능
  static const _recommended = {
    '🎄 크리스마스': ['festive', 'vintage', 'pop'],
    '🍻 팀 회식': ['warm', 'neon', 'modern'],
    '🥂 연말 파티': ['festive', 'neon', 'pop'],
    '🎂 생일 축하': ['festive', 'cute', 'render3d'],
    '🏃 동호회 모임': ['dreamy', 'line', 'sketch'],
    '🍱 소풍/피크닉': ['vintage', 'japanese', 'papercut'],
    '⛺ 캠핑': ['vintage', 'papercut', 'minimal'],
    '🥾 등산/트레킹': ['vintage', 'sketch', 'minimal'],
    '🎬 영화 감상': ['blueprint', 'line', 'minimal'],
    '🎲 보드게임': ['pixel', 'webtoon', 'cute'],
    '☕ 브런치/카페': ['japanese', 'clay', 'papercut'],
    '⚽ 운동/스포츠': ['modern', 'pop', 'neon'],
    '🎨 전시회/공연': ['oil', 'blueprint', 'pop'],
    '🏖️ 당일치기': ['japanese', 'render3d', 'neon'],
    '📚 독서모임': ['line', 'sketch', 'papercut'],
  };

  // Step2 — 카테고리/키워드에 맞춘 AI 추천 인사말 (탭하면 안내 메시지에 적용)
  static const _greetingTemplates = {
    '🎄 크리스마스': [
      '올해도 따뜻한 크리스마스가 될 수 있도록, 소중한 분들을 초대합니다.',
      '트리 아래에서 소중한 사람들과 잊지 못할 추억을 만들어요.',
      '눈 내리는 겨울밤, 함께 모여 따뜻한 시간을 보내요.',
    ],
    '🍻 팀 회식': [
      '올해도 수고 많으셨습니다. 팀원들과 편안한 회식 자리를 마련했어요.',
      '고된 일상 뒤, 맛있는 음식과 함께하는 팀의 시간이 될 거예요.',
      '함께 웃고 이야기 나눌 즐거운 회식에 초대합니다.',
    ],
    '🥂 연말 파티': [
      '한 해를 마무리하는 특별한 파티에 초대합니다.',
      '올해의 감사를 담아, 함께 잊지 못할 밤을 준비했어요.',
      '떠나는 해를 빛내줄 파티, 함께해 주세요.',
    ],
    '🎂 생일 축하': [
      '생일을 진심으로 축하합니다! 소중한 분들과 함께 기뻐하고 싶어요.',
      '케이크 자르고 소원 빌 시간, 함께해 주세요.',
      '특별한 날을 함께 축하해 줄 소중한 분들을 초대합니다.',
    ],
    '🏃 동호회 모임': [
      '좋아하는 것을 함께 나누는 모임에 초대합니다.',
      '함께 운동하고 이야기 나눌 즐거운 시간이에요.',
      '같은 취향을 가진 분들과의 만남, 기대됩니다.',
    ],
    '🍱 소풍/피크닉': [
      '잔디 위에서 맛있는 음식과 웃음 가득한 소풍이에요.',
      '도시를 벗어나 특별한 하루, 함께 떠나요.',
      '맑은 날씨 아래 함께하는 피크닉, 초대합니다.',
    ],
    '⛺ 캠핑': [
      '별이 쏟아지는 밤, 모닥불 앞에서 소중한 추억을 만들어요.',
      '숲속에서 보내는 특별한 캠핑, 함께해 주세요.',
      '자연 속에서 함께하는 캠핑의 즐거움에 초대합니다.',
    ],
    '🥾 등산/트레킹': [
      '함께 정상까지 오르는 즐거운 시간이 될 거예요.',
      '좋은 공기와 멋진 전망, 함께 누려요.',
      '함께 걷는 즐거움, 산행 모임에 초대합니다.',
    ],
    '🎬 영화 감상': [
      '좋은 영화와 좋은 사람들, 함께 관람 모임에 초대합니다.',
      '스크린 앞에서 즐거운 시간 보내요.',
      '함께 감상하고 이야기 나누는 영화의 밤이에요.',
    ],
    '🎲 보드게임': [
      '보드게임 한 판 어때요? 즐거운 게임의 밤에 초대합니다.',
      '함께 웃고 경쟁하는 재미있는 시간이에요.',
      '게임으로 시작되는 즐거운 모임, 함께해요.',
    ],
    '☕ 브런치/카페': [
      '맛있는 브런치와 좋은 대화, 여유로운 시간을 함께해요.',
      '따뜻한 카페에서 소중한 분들과 여유를 즐겨요.',
      '느긋한 오후, 맛있는 음식과 함께해요.',
    ],
    '⚽ 운동/스포츠': [
      '함께 땀 흘리고 즐기는 스포츠 모임에 초대합니다.',
      '팀워크가 빛나는 즐거운 시간, 함께해요.',
      '함께 운동하며 보내는 활기찬 시간이에요.',
    ],
    '🎨 전시회/공연': [
      '좋은 작품과 공연을 함께 감상하는 시간을 마련했어요.',
      '예술과 문화의 즐거움, 함께 나눠요.',
      '감성적인 시간을 함께할 분들을 초대합니다.',
    ],
    '🏖️ 당일치기': [
      '도시를 벗어나 당일치기 여행, 함께 떠나요.',
      '가까운 곳에서 특별한 하루를 보내요.',
      '함께 떠나는 짧고 즐거운 여행에 초대합니다.',
    ],
    '📚 독서모임': [
      '좋은 책과 깊은 대화, 독서모임에 초대합니다.',
      '함께 읽고 나누는 지적인 시간이 될 거예요.',
      '책 이야기로 시작되는 따뜻한 모임이에요.',
    ],
  };

  // 카테고리 템플릿 + 키워드 변형으로 추천 인사말 3종 생성 (AI 생성 실패 시 폴백)
  List<String> _greetingList() {
    if (_aiGreetings.isNotEmpty) return _aiGreetings;
    final base =
        _greetingTemplates[_category] ?? _greetingTemplates.values.first;
    final kw = _phrase.text.trim();
    if (kw.isEmpty) return base;
    final short = kw.length > 20 ? '${kw.substring(0, 20)}…' : kw;
    return [base[0], '‘$short’ — 이런 분위기의 자리를 마련했어요. 함께해 주세요!', base[2]];
  }

  /// AI 인사말 생성 — /api/generate-greeting (Cloudflare Workers AI)
  /// 실패 시 템플릿 폴백을 그대로 사용한다.
  Future<void> _loadGreetings() async {
    setState(() => _greetingsLoading = true);
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-greeting'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'category': _category.replaceAll(RegExp(r'^[^\w가-힣]+'), ''),
          'style': _styles[_style] ?? _style,
          'phrase': _phrase.text.trim(),
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['greetings'] is List) {
        final list = (data['greetings'] as List)
            .whereType<String>()
            .toList();
        if (list.isNotEmpty) {
          setState(() {
            _aiGreetings = list;
            _greetingIndex = 0;
          });
        }
      }
    } catch (_) {
      // 실패 시 템플릿 유지
    } finally {
      if (mounted) setState(() => _greetingsLoading = false);
    }
  }

  int _step = 0;
  String _category = _categories.first;
  String _style = 'warm';
  int _greetingIndex = 0;
  bool _showAllStyles = false;
  List<String> _aiGreetings = [];
  bool _greetingsLoading = false;

  // Step2 입력값
  final _title = TextEditingController();
  final _capacity = TextEditingController();
  final _placeName = TextEditingController();
  final _placeAddress = TextEditingController();
  final _placeUrl = TextEditingController();
  final _description = TextEditingController();
  final _phrase = TextEditingController();
  DateTime? _eventAt;

  // Step3 — 생성된 시안 후보
  final List<String> _candidates = [];
  int _selected = -1;
  bool _generating = false;
  bool _submitting = false;
  String? _error;
  String? _message;

  // 갤러리 (이전 생성물 재사용)
  List<String> _gallery = [];
  bool _galleryLoading = true;

  @override
  void initState() {
    super.initState();
    _description.text = _greetingList().first;
    _loadGallery();
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _capacity,
      _placeName,
      _placeAddress,
      _placeUrl,
      _description,
      _phrase,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadGallery() async {
    try {
      final client = Supabase.instance.client;
      final res = await client.storage.from(_bucket).list(
        path: _aiPrefix,
        searchOptions: const SearchOptions(
          limit: 48,
          sortBy: SortBy(column: 'created_at', order: 'desc'),
        ),
      );
      final urls = res
          .where(
            (f) =>
                f.name.endsWith('.jpg') ||
                f.name.endsWith('.jpeg') ||
                f.name.endsWith('.png'),
          )
          .map(
            (f) => client.storage
                .from(_bucket)
                .getPublicUrl('$_aiPrefix${f.name}'),
          )
          .toList();
      if (mounted) setState(() => _gallery = urls);
    } catch (_) {
      // 목록 조회 실패는 무시
    } finally {
      if (mounted) setState(() => _galleryLoading = false);
    }
  }

  /// AI 이미지 생성 — /api/generate-image (Cloudflare Workers AI)
  /// 매 호출이 새 시안 후보 1장을 추가한다.
  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-image'),
      );
      req.headers.contentType = ContentType.json;
      final phraseParts = [
        _category.replaceAll(RegExp(r'^[^\w가-힣]+'), ''),
        _phrase.text.trim(),
      ].where((s) => s.isNotEmpty).join(', ');
      req.write(
        jsonEncode({
          'theme': _style,
          'phrase': phraseParts,
          'title': _title.text.trim(),
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['url'] is String) {
        setState(() {
          _candidates.add(data['url'] as String);
          _selected = _candidates.length - 1;
        });
        _loadGallery();
      } else {
        setState(
          () => _error = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  bool _validateStep2() {
    if (_title.text.trim().isEmpty) {
      setState(() => _message = '모임 이름을 입력해주세요.');
      return false;
    }
    if (_eventAt == null) {
      setState(() => _message = '일시를 선택해주세요.');
      return false;
    }
    if (int.tryParse(_capacity.text.trim()) == null ||
        int.parse(_capacity.text.trim()) <= 0) {
      setState(() => _message = '정원을 입력해주세요.');
      return false;
    }
    setState(() => _message = null);
    return true;
  }

  /// 초대장 생성 — create_screen과 동일한 create_invitation_v4 RPC 경로
  /// (AI 이미지는 공개 URL이므로 E2EE 이미지 처리는 생략)
  Future<void> _submit() async {
    if (_selected < 0 || _selected >= _candidates.length) {
      setState(() => _message = '먼저 AI 이미지를 생성해주세요.');
      return;
    }
    if (!_validateStep2()) return;
    setState(() {
      _submitting = true;
      _message = null;
    });
    try {
      final client = Supabase.instance.client;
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
          'p_place_image_url': _candidates[_selected],
          'p_place_url': _normalizeUrl(_placeUrl.text.trim()),
          'p_place_image_enc_path': null,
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
      if (respKeyPair != null) {
        await saveResponseKey(invId, respKeyPair);
      }
      await recordRegistryVisit(slug, _title.text.trim(), role: 'made');
      final adminToken = result['admin_token'] as String?;
      if (adminToken != null && adminToken.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('wslrun_admin_app:$slug', adminToken);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('초대장이 생성되었습니다.')),
      );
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

  /// URL 정규화 — 스킴 없으면 https:// 부착 (create_screen과 동일)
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
        // 브랜드 헤더 — 만들기 탭과 동일한 노란 배경 강조 배지 (상태바 겹침 방지 SafeArea)
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: kYellow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  '✨ AI 초대장 만들기',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
              ),
            ),
          ),
        ),
        // 상단 실시간 미리보기 카드
        _buildPreviewCard(),
        _buildStepIndicator(),
        // 하단 단계별 패널
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            decoration: const BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 10,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              children: [
                Expanded(child: _buildStepContent()),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _message!,
                      style: const TextStyle(color: kDanger, fontSize: 13),
                    ),
                  ),
                _buildBottomButtons(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 상단 미리보기 — 선택 테마 배경 + 제목/인사말/일시·장소 실시간 반영
  Widget _buildPreviewCard() {
    final (bg, fg) = switch (_style) {
      'minimal' => (const Color(0xFFEDF2F4), kInk),
      'dreamy' => (const Color(0xFFE8DFF0), kInk),
      'modern' => (const Color(0xFFE4E9F2), kInk),
      'festive' => (const Color(0xFF3D2B4F), Colors.white),
      'vintage' => (const Color(0xFFD9C7A7), kInk),
      'japanese' => (const Color(0xFFF6E8E4), kInk),
      'oil' => (const Color(0xFF3E2F23), Colors.white),
      'line' => (const Color(0xFFF2F2F2), kInk),
      'cute' => (const Color(0xFFFFF3D6), kInk),
      'neon' => (const Color(0xFF141432), Colors.white),
      'clay' => (const Color(0xFFE8C4B8), kInk),
      'pixel' => (const Color(0xFF23233D), Colors.white),
      'sketch' => (const Color(0xFFF7F2EC), kInk),
      'pop' => (const Color(0xFFFFE066), kInk),
      'blueprint' => (const Color(0xFF1D4E89), Colors.white),
      'webtoon' => (const Color(0xFFE8F4FF), kInk),
      'render3d' => (const Color(0xFFE6F0E8), kInk),
      'papercut' => (const Color(0xFFF3E0BE), kInk),
      'chalk' => (const Color(0xFF2E3B33), Colors.white),
      _ => (const Color(0xFF4A3B2A), Colors.white),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Container(
        height: 190,
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 12,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -10,
              bottom: -10,
              child: Icon(
                Icons.auto_awesome,
                size: 130,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$_category · ${_styles[_style]}',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 20,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _title.text.trim().isEmpty ? '초대합니다.' : _title.text.trim(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg == Colors.white ? const Color(0xFFFFD166) : kInk,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _description.text,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '📅 ${_eventAt == null ? '일시 미정' : formatEventAt(_eventAt!.toIso8601String())}  |  📍 ${_placeName.text.trim().isEmpty ? '장소 미정' : _placeName.text.trim()}',
                      style: TextStyle(color: fg, fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepIndicator() {
    final steps = ['1. 테마', '2. 정보 입력', '3. 시안 선택'];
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
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
      child: Row(
        children: [
          stepItem(0),
          Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: _step >= 1 ? kYellowDark : kLine,
            ),
          ),
          stepItem(1),
          Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: _step >= 2 ? kYellowDark : kLine,
            ),
          ),
          stepItem(2),
        ],
      ),
    );
  }

  Widget _buildStepContent() {
    return SingleChildScrollView(
      child: switch (_step) {
        0 => _buildStep1(),
        1 => _buildStep2(),
        _ => _buildStep3(),
      },
    );
  }

  /// 화풍 선택 카드 — 추천 여부와 무관하게 탭하면 _style 변경
  Widget _styleCard(String key, {bool star = false}) {
    final selected = _style == key;
    return InkWell(
      onTap: () => setState(() => _style = key),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? kYellow.withValues(alpha: 0.18) : kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? kYellowDark : kLine,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          '${star ? '⭐ ' : ''}${_styles[key] ?? key}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? kInk : kText,
          ),
        ),
      ),
    );
  }

  // Step1 — 모임 종류 + 화풍 + 분위기 키워드
  Widget _buildStep1() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '어떤 모임인가요?',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 10),
        // 3줄 가로 스크롤 그리드 — 옆으로 밀어 전체 카테고리 탐색
        SizedBox(
          height: 136,
          child: GridView.count(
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
                  selectedColor: kYellow.withValues(alpha: 0.4),
                  onSelected: (_) => setState(() => _category = cat),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 18),
        // 카테고리별 추천 화풍 — 추천을 먼저 보여주고 전체 화풍도 선택 가능
        Text(
          '⭐ $_category 에 어울리는 화풍',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 2.6,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: (_recommended[_category] ?? const <String>[])
              .map((key) => _styleCard(key, star: true))
              .toList(),
        ),
        const SizedBox(height: 14),
        // 전체 화풍 — 접기/펼치기
        InkWell(
          onTap: () => setState(() => _showAllStyles = !_showAllStyles),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Text(
                  '전체 화풍',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const Spacer(),
                Text(
                  _showAllStyles ? '접기' : '보기 (${_styles.length})',
                  style: const TextStyle(fontSize: 12, color: kSubText),
                ),
                Icon(
                  _showAllStyles
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 18,
                  color: kSubText,
                ),
              ],
            ),
          ),
        ),
        if (_showAllStyles) ...[
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final entries = _styles.entries.toList();
              return Column(
                children: [
                  for (var r = 0; r < (entries.length / 2).ceil(); r++)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: r < (entries.length / 2).ceil() - 1 ? 8 : 0,
                      ),
                      child: Row(
                        children: [
                          for (var c = 0; c < 2; c++)
                            if (r * 2 + c < entries.length)
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: c == 0 ? 8 : 0,
                                  ),
                                  child: _styleCard(entries[r * 2 + c].key),
                                ),
                              ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 24),
        TextField(
          controller: _phrase,
          decoration: fieldDecoration(
            null,
            hint: '분위기 키워드 (선택, 예: 삼겹살, 불꽃놀이, 케이크)',
          ),
          maxLength: 100,
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // Step2 — AI 인사말 추천 + 제목/일시/정원/장소/안내 메시지
  Widget _buildStep2() {
    final greetings = _greetingList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
              const Text('AI 생성 중', style: TextStyle(fontSize: 11, color: kSubText)),
            ],
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 86,
          child: PageView.builder(
            controller: PageController(viewportFraction: 0.9),
            itemCount: greetings.length,
            onPageChanged: (idx) => setState(() => _greetingIndex = idx),
            itemBuilder: (context, idx) {
              final isSelected = _greetingIndex == idx;
              return GestureDetector(
                onTap: () => setState(() {
                  _greetingIndex = idx;
                  _description.text = greetings[idx];
                }),
                child: Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFFFFF8E7) : kBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected ? const Color(0xFFFFB703) : kLine,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    greetings[idx],
                    style: const TextStyle(fontSize: 13, height: 1.35),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          decoration: fieldDecoration('모임 이름 *'),
          maxLength: 60,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        // 일시 — 날짜+시간 단일 피커 (만들기 탭과 동일)
        OutlinedButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDialog<DateTime>(
              context: context,
              builder: (_) => DateTimePickerDialog(
                initial: _eventAt ?? now.add(const Duration(days: 1)),
                firstDate: DateTime(now.year, now.month, now.day),
                lastDate: now.add(const Duration(days: 365)),
              ),
            );
            if (picked != null) setState(() => _eventAt = picked);
          },
          icon: const Icon(Icons.event_outlined, color: kSubText),
          label: Text(
            _eventAt == null ? '일시 *' : formatEventAt(_eventAt!.toIso8601String()),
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
        const SizedBox(height: 14),
        TextField(
          controller: _capacity,
          decoration: fieldDecoration('정원 *', hint: '예: 5'),
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _placeName,
          decoration: fieldDecoration('장소'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _placeAddress,
          decoration: fieldDecoration(
            '주소',
            helper: '입력한 주소는 카카오지도와 자동링크 됩니다',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _placeUrl,
          decoration: fieldDecoration('홈페이지 링크', hint: 'https://example.com'),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _description,
          decoration: fieldDecoration(null, hint: '안내 메시지'),
          maxLines: 3,
          minLines: 2,
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // Step3 — 시안 후보 선택 + E2EE 안내
  Widget _buildStep3() {
    final selectedUrl =
        (_selected >= 0 && _selected < _candidates.length)
        ? _candidates[_selected]
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '생성된 AI 초대장 시안',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            TextButton.icon(
              onPressed: _generating ? null : _generate,
              icon: const Icon(Icons.refresh, size: 16),
              label: Text(
                _generating ? '생성 중...' : '다시 생성',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_generating && _candidates.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_candidates.isEmpty)
          Container(
            height: 200,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kLine),
            ),
            child: const Text(
              '아직 생성된 시안이 없습니다.\n"다시 생성"을 눌러 이미지를 만들어주세요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kSubText, fontSize: 13),
            ),
          )
        else ...[
          // 선택된 시안 큰 미리보기
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.network(
              selectedUrl!,
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : const SizedBox(
                      height: 220,
                      child: Center(child: CircularProgressIndicator()),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          // 후보 썸네일 가로 스크롤
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _candidates.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final selected = i == _selected;
                return GestureDetector(
                  onTap: () => setState(() => _selected = i),
                  child: Container(
                    width: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? kYellowDark : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        _candidates[i],
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: kLine,
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: kDanger, fontSize: 13),
            ),
          ),
        const SizedBox(height: 14),
        // E2EE 보안 안내
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF4FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF2B59C3).withValues(alpha: 0.3),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.lock_outline, color: Color(0xFF2B59C3), size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  '[종단간 암호화 - E2EE] 기술로 서버 관리자도 볼 수 없어요. 안전하게 보호됩니다.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF1D3557),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // 이전 생성 이미지 갤러리 — 재사용 가능
        if (!_galleryLoading && _gallery.isNotEmpty) ...[
          const Text(
            '이전에 만든 이미지',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _gallery.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => setState(() {
                  _candidates.add(_gallery[i]);
                  _selected = _candidates.length - 1;
                }),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    _gallery[i],
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 72,
                      color: kLine,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBottomButtons() {
    if (_step < 2) {
      return Row(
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
              onPressed: () {
                setState(() => _message = null);
                if (_step == 1) _loadGreetings();
                setState(() => _step++);
              },
              child: Text(_step == 0 ? '다음: 정보 입력' : 'AI 초대장 생성하기'),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => setState(() => _step--),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text('수정'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: ElevatedButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: const Icon(Icons.chat_bubble, color: kInk, size: 18),
            label: Text(
              _submitting ? '생성 중...' : '초대장 만들기',
              style: const TextStyle(color: kInk, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: kYellow,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }
}
