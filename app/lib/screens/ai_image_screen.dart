import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../bgm.dart';
import '../categories.dart';
import '../category_chip_grid.dart';
import '../image_upload.dart';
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
  // AI 갤러리는 웹 /api/ai-images 경유 (R2 wslrun-images/ai/)

  // Step1 — 모임 종류 칩 + 화풍(테마) 2열 그리드 (월별 부스트 순서는 categories.dart)
  static List<String> get _categories => orderedCategories();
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
    '🧳 여행': ['japanese', 'papercut', 'render3d'],
    '📚 독서모임': ['line', 'sketch', 'papercut'],
    '💍 결혼식/청첩장': ['minimal', 'japanese', 'vintage'],
    '👶 돌잔치/회혼잔치': ['cute', 'warm', 'papercut'],
    '🎓 입학/졸업식': ['pop', 'render3d', 'modern'],
    '🎊 개업/기념식': ['modern', 'pop', 'vintage'],
    '💐 기념일 파티': ['dreamy', 'warm', 'japanese'],
    '✨ 기타': ['warm', 'minimal', 'japanese'],
  };

  // Step2 — 카테고리/키워드에 맞춘 AI 추천 인사말 (탭하면 안내 메시지에 적용)
  static const _greetingTemplates = {
    '🎄 크리스마스': [
      '올해도 함께할 수 있어 정말 기쁩니다. 트리 아래에서 소중한 분들과 잊지 못할 추억을 만들 수 있도록, 따뜻한 마음을 담아 초대합니다.',
      '눈 내리는 겨울밤, 따뜻한 공간에서 소중한 사람들과 함께하는 크리스마스가 되길 바랍니다. 맛있는 음식과 좋은 이야기로 마음까지 풍성해지는 시간이 될 거예요.',
      '함께 모여 웃고 이야기 나누는 것만으로도 특별한 크리스마스가 됩니다. 올 한 해도 고생 많으셨고, 새해에는 더 좋은 일만 가득하길 응원하며 초대합니다.',
    ],
    '🍻 팀 회식': [
      '올해도 수고 많으셨습니다. 팀원들과 편안한 자리에서 한 해의 피로를 풀고, 맛있는 음식과 함께하는 소중한 시간을 마련했으니 부담 없이 함께해 주세요.',
      '고된 일상 뒤에 찾아오는 회식은 언제나 반가운 소식이죠. 팀의 웃음과 좋은 대화가 오가는 즐거운 자리가 될 수 있도록 최선을 다해 준비했습니다.',
      '서로의 수고를 격려하고 좋은 기억을 나누는 시간이 필요한 때입니다. 이번 회식에서 팀원들과 더 가까워지는 즐거운 시간을 보내요.',
    ],
    '🥂 연말 파티': [
      '한 해를 마무리하는 특별한 파티에 초대합니다. 떠나는 해의 감사를 담고, 다가올 새해의 설렘을 함께 나눌 수 있는 자리를 준비했어요.',
      '올해도 정말 고생 많으셨습니다. 잊지 못할 추억을 만들 수 있도록 화려하고 즐거운 파티를 준비했으니, 함께해 주시면 감사하겠습니다.',
      '한 해의 끝자락에서 모이는 특별한 밤입니다. 올해의 성과를 자랑하고 새해의 포부를 나누며, 잊지 못할 시간을 만들어봐요.',
    ],
    '🎂 생일 축하': [
      '생일을 진심으로 축하합니다! 평소에 고마웠던 마음을 전하고, 소중한 분들과 함께 기쁨을 나누고 싶어 이 자리를 마련했습니다.',
      '특별한 날을 함께 축하해 줄 소중한 분들을 초대합니다. 케이크 자르고 소원 빌 시간, 웃음과 축하로 가득 채워봐요.',
      '생일은 한 해에 한 번뿐인 특별한 날입니다. 여러분과 함께라면 더 특별하고 행복한 하루가 될 거예요. 함께 축하해 주세요!',
    ],
    '🏃 동호회 모임': [
      '좋아하는 것을 함께 나누는 모임에 초대합니다. 같은 취향을 가진 분들과 편하게 이야기 나누고, 함께하는 즐거움을 만끽해요.',
      '함께 운동하고 이야기 나눌 즐거운 시간입니다. 실력보다 함께하는 마음이 더 중요하니, 부담 없이 참여해 주세요.',
      '취미를 공유하는 소중한 시간이에요. 새로운 인연을 만들고, 함께 성장하는 즐거운 모임이 될 거라 기대됩니다.',
    ],
    '🍱 소풍/피크닉': [
      '잔디 위에서 맛있는 음식과 웃음 가득한 소풍이에요. 도시의 소음을 벗어나 특별한 하루를 함께 보내고 싶습니다.',
      '맑은 날씨 아래 함께하는 피크닉에 초대합니다. 좋아하는 음식을 나눠 먹고, 좋은 추억을 만들 수 있는 시간이 될 거예요.',
      '도시를 벗어나 자연 속에서 보내는 특별한 하루입니다. 함께 떠나서 편안하고 즐거운 시간을 만들어봐요.',
    ],
    '⛺ 캠핑': [
      '별이 쏟아지는 밤, 모닥불 앞에서 소중한 추억을 만들어요. 자연 속에서 함께하는 캠핑의 즐거움을 나누고 싶습니다.',
      '숲속에서 보내는 특별한 캠핑에 초대합니다. 텐트에서 하룻밤을 보내며 자연과 교감하는 특별한 경험을 함께해요.',
      '일상의 스트레스를 잊고 자연 속에서 재충전할 수 있는 시간이 될 거예요. 함께 캠핑하며 특별한 추억을 만들어봐요.',
    ],
    '🥾 등산/트레킹': [
      '함께 정상까지 오르는 즐거운 시간이 될 거예요. 좋은 공기와 멋진 전망을 함께 누리며, 서로 격려하며 올라가요.',
      '좋은 공기와 멋진 전망, 함께 누려요. 걷는 것 자체가 즐거움이 되는 산행 모임에 초대합니다.',
      '함께 걷는 즐거움, 산행 모임에 초대합니다. 초보자도 환영하니, 건강한 몸과 마음으로 함께해 주세요.',
    ],
    '🎬 영화 감상': [
      '좋은 영화와 좋은 사람들, 함께 관람 모임에 초대합니다. 스크린 앞에서 즐거운 시간을 보내고, 감상 후 이야기 나누는 자리예요.',
      '함께 감상하고 이야기 나누는 영화의 밤이에요. 같은 작품을 보며 각자의 감상을 나누는 특별한 시간이 될 거예요.',
      '좋은 영화는 좋은 사람들과 함께 볼 때 더 즐겁습니다. 함께 관람하고, 영화에 대한 생각을 나누는 모임에 초대합니다.',
    ],
    '🎲 보드게임': [
      '보드게임 한 판 어때요? 함께 웃고 경쟁하는 재미있는 시간에 초대합니다. 게임을 좋아하는 분들이라면 누구나 환영해요.',
      '함께 웃고 경쟁하는 재미있는 시간이에요. 다양한 보드게임을 준비했으니, 게임의 밤을 함께 즐겨요.',
      '게임으로 시작되는 즐거운 모임에 초대합니다. 승부욕과 우정이 공존하는 특별한 시간, 함께해요.',
    ],
    '☕ 브런치/카페': [
      '맛있는 브런치와 좋은 대화, 여유로운 시간을 함께해요. 느긋한 오후에 맛있는 음식을 나누며 소중한 시간을 보내요.',
      '따뜻한 카페에서 소중한 분들과 여유를 즐겨요. 맛있는 디저트와 커피로 시작되는 편안한 모임입니다.',
      '느긋한 오후, 맛있는 음식과 함께해요. 바쁜 일상에서 잠시 벗어나 여유로운 시간을 함께 나누고 싶습니다.',
    ],
    '⚽ 운동/스포츠': [
      '함께 땀 흘리고 즐기는 스포츠 모임에 초대합니다. 팀워크가 빛나는 즐거운 시간, 함께해요.',
      '함께 운동하며 보내는 활기찬 시간이에요. 건강도 챙기고, 즐거움도 나누는 운동 모임입니다.',
      '운동의 즐거움과 건강의 혜택을 함께 누려요. 초보자도 환영하니 부담 없이 함께해 주세요.',
    ],
    '🎨 전시회/공연': [
      '좋은 작품과 공연을 함께 감상하는 시간을 마련했어요. 예술과 문화의 즐거움을 함께 나누고 싶은 분들을 초대합니다.',
      '예술과 문화의 즐거움, 함께 나눠요. 감성적인 시간을 함께할 분들과 특별한 경험을 만들고 싶습니다.',
      '좋은 공연과 전시를 함께 즐기는 시간이에요. 문화의 향기를 함께 맡으며, 예술적 감성을 공유해요.',
    ],
    '🏖️ 당일치기': [
      '도시를 벗어나 당일치기 여행, 함께 떠나요. 가까운 곳에서 특별한 하루를 보내며, 소중한 추억을 만들어요.',
      '가까운 곳에서 특별한 하루를 보내요. 여행의 설렘을 하루 만에 느낄 수 있는 당일치기 모임입니다.',
      '함께 떠나는 짧고 즐거운 여행에 초대합니다. 바쁜 일상에서 잠시 벗어나, 특별한 하루를 함께 만들어요.',
    ],
    '🧳 여행': [
      '좋은 곳에서 좋은 사람들과 함께하는 여행, 함께 떠나요. 새로운 풍경과 이야기가 가득한 시간이 될 거예요.',
      '함께 계획하고 함께 떠나는 여행에 초대합니다. 맛있는 음식과 멋진 풍경, 좋은 추억을 함께 만들어요.',
      '여행의 설렘을 나눌 수 있도록 자리를 마련했습니다. 즐거운 동행과 특별한 순간들을 기대하고 있어요.',
    ],
    '📚 독서모임': [
      '좋은 책과 깊은 대화, 독서모임에 초대합니다. 함께 읽고 나누는 지적인 시간이 될 거예요.',
      '함께 읽고 나누는 지적인 시간이 될 거예요. 책 이야기로 시작되는 따뜻한 모임이에요.',
      '책 이야기로 시작되는 따뜻한 모임이에요. 다양한 책을 함께 읽고, 깊이 있는 대화를 나누는 시간이 될 거예요.',
    ],
    '💍 결혼식/청첩장': [
      '저희의 새로운 시작을 함께 축복해 주시면 감사하겠습니다. 두 사람이 서로를 아끼며 평생 함께하겠다는 서약의 자리에, 소중한 분들을 모시고 싶습니다.',
      '평생을 함께하겠다는 약속의 날입니다. 축복과 덕담을 나눌 수 있도록, 가장 소중한 분들을 자리에 모십니다.',
      '새로운 부부의 출발을 함께 기뻐해 주시면 감사하겠습니다. 두 사람이 서로에게 더 빛나는 사람이 되길 바라는 마음을 담아 초대합니다.',
    ],
    '👶 돌잔치/회혼잔치': [
      '아기의 첫 생일을 가족과 함께 축하하는 자리를 마련했습니다. 건강하게 자라온 우리 아이의 소중한 순간을 함께 나눠주세요.',
      '소중한 분들의 축복이 가득하길 바랍니다. 우리 가족의 기쁜 날을 함께 축하해 주시면 감사하겠습니다.',
      '가족의 기쁜 날을 함께 나누고 싶어 자리를 마련했습니다. 따뜻한 축복과 덕담을 들려주시면 큰 힘이 됩니다.',
    ],
    '🎓 입학/졸업식': [
      '새로운 시작을 축하합니다! 앞으로의 여정이 더 빛나길 바라며, 소중한 분들과 함께 기쁜 순간을 나누고 싶습니다.',
      '졸업과 입학, 새로운 장을 여는 특별한 날입니다. 축하와 응원을 나눌 수 있도록 함께해 주세요.',
      '학업의 결실을 함께 축하하는 자리입니다. 앞으로의 도약을 응원하며, 기쁜 순간을 함께 나누고 싶습니다.',
    ],
    '🎊 개업/기념식': [
      '새로운 출발을 축하하는 자리를 마련했습니다. 여러분의 성원과 축복이 큰 힘이 되리라 믿습니다. 많은 관심 부탁드립니다.',
      '기념할 만한 성과를 함께 축하하고 싶어 자리를 마련했습니다. 따뜻한 축하와 응원을 들려주세요.',
      '함께 성장해 온 시간에 감사하며, 새로운 출발을 축하하는 자리에 초대합니다. 많은 성원 부탁드립니다.',
    ],
    '💐 기념일 파티': [
      '함께한 세월을 기념하는 특별한 밤입니다. 서로에게 고마웠던 마음을 전하고, 앞으로의 행복을 함께 약속하는 자리에 초대합니다.',
      '잊지 못할 추억을 만든 우리의 기념일을 함께 축하해 주세요. 사랑과 행복이 가득한 자리가 될 수 있도록 준비했습니다.',
      '서로에게 전하고 싶었던 마음을 담아 기념일 파티를 준비했습니다. 함께 웃고 이야기 나누며 특별한 시간을 만들어봐요.',
    ],
    '✨ 기타': [
      '소중한 분들과 함께하는 소중한 시간, 이 자리에 초대합니다. 편안한 마음으로 함께해 주세요.',
      '좋은 사람들과 함께하는 즐거운 모임에 초대합니다. 부담 없이 참여해 따뜻한 시간을 나눠요.',
      '함께 모여 이야기 나누고 즐거운 시간을 보낼 수 있도록 자리를 마련했습니다. 많은 관심 부탁드립니다.',
    ],
  };

  // 카테고리 템플릿 + 키워드 변형으로 추천 인사말 3종 생성 (AI 생성 실패 시 폴백)
  List<String> _templateGreetings() {
    final base =
        _greetingTemplates[_category] ?? _greetingTemplates.values.first;
    final kw = _phrase.text.trim();
    if (kw.isEmpty) return base;
    final short = kw.length > 20 ? '${kw.substring(0, 20)}…' : kw;
    return [base[0], '‘$short’ — 이런 분위기의 자리를 마련했어요. 함께해 주세요!', base[2]];
  }

  List<String> _greetingList() {
    if (_aiGreetings.isNotEmpty) return _aiGreetings;
    return _templateGreetings();
  }

  /// AI 인사말 생성 — /api/generate-greeting (Cloudflare Workers AI)
  /// 실패 시 템플릿 폴백을 그대로 사용한다.
  /// 성공 시 안내 메시지란에 첫 문구 자동 입력 — 기본 문구/이전 AI값일 때만
  /// (사용자가 직접 수정했거나 카루셀에서 선택한 문구는 보존)
  int _greetingAttempt = 0;

  Future<void> _loadGreetings({bool force = false}) async {
    final phrase = _phrase.text.trim();
    // 인사말 키워드가 없으면 AI 추천 인사말 생성/표시 안 함
    if (phrase.isEmpty) return;
    final key = '$_category|$_style|$phrase';
    if (!force && _greetingsFor == key && _aiGreetings.isNotEmpty) return;
    _greetingsFor = key;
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
          'phrase': phrase,
          'attempt': _greetingAttempt,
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
          // 안내 메시지란 자동 입력 — 정보 단계(_step<2)이고 사용자가 직접
          // 수정하지 않았으며 기본 문구/이전 AI값일 때만 덮어씀
          if (_step < 2 &&
              !_descTouched &&
              (_description.text == _initialDesc ||
                  _description.text == _autoDesc)) {
            _autoDesc = list.first;
            _description.text = list.first;
          }
        }
      }
    } catch (_) {
      // 실패 시 템플릿 유지
    } finally {
      if (mounted) setState(() => _greetingsLoading = false);
    }
  }

  /// 테마·화풍·키워드 변경 — 0.6초 디바운스 후 AI 인사말 재생성
  void _scheduleGreetings() {
    if (_bgmAuto) {
      setState(() => _bgm = suggestBgm('$_category ${_phrase.text}'));
    }
    _greetingDebounce?.cancel();
    _greetingDebounce =
        Timer(const Duration(milliseconds: 600), _loadGreetings);
  }

  /// 테마+화풍에 맞는 AI 일러스트 미리보기 생성 — /api/generate-image
  /// 버튼 클릭 시에만 호출, 조합별 세션 캐시. [force]면 캐시 무시하고 재생성
  Future<void> _loadPreviewImage({bool force = false}) async {
    final key = '$_category|$_style|$_imageStyle';
    final cached = _previewImages[key];
    if (!force && cached != null) {
      setState(() => _previewImageUrl = cached);
      return;
    }
    setState(() {
      _previewLoading = true;
      if (!force) _previewImageUrl = null;
    });
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-image'),
      );
      req.headers.contentType = ContentType.json;
      final cat = _category.replaceAll(RegExp(r'^[^\w가-힣]+'), '');
      req.write(
        jsonEncode({
          'theme': _style,
          'imageStyle': _imageStyle,
          'phrase': cat,
          'category': cat,
          'fresh': force,
          'exclude': [
            if (_previewImageUrl != null) _previewImageUrl,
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
        _previewImages[key] = url;
        if ('$_category|$_style|$_imageStyle' == key) {
          setState(() => _previewImageUrl = url);
        }
      }
    } catch (_) {
      // 생성 실패 시 미리보기 없음
    } finally {
      if (mounted) setState(() => _previewLoading = false);
    }
  }

  int _step = 0;
  String _category = orderedCategories().first;
  String _style = 'warm';
  // 이미지 매체 — illustration(기본) / photo(실사 사진)
  String _imageStyle = 'illustration';
  int _greetingIndex = 0;
  bool _showAllStyles = false;
  List<String> _aiGreetings = [];
  bool _greetingsLoading = false;
  Timer? _greetingDebounce;
  // 생성 dedupe 키 + 안내 메시지 자동 입력 추적 (사용자 수정 보존)
  String _greetingsFor = '';
  String _autoDesc = '';
  String _initialDesc = '';
  // 사용자가 안내 메시지를 직접 수정했는지 — true면 AI 자동 입력 차단 (수정 내용 보존)
  bool _descTouched = false;
  // AI 일러스트 미리보기 — 테마 단계 버튼 클릭 시 생성 (테마+화풍 조합별 캐시)
  String? _previewImageUrl;
  bool _previewLoading = false;
  // 미리보기를 확인 단계 시안으로 시드했는지 — 최초 1회만
  bool _previewSeeded = false;
  final _previewImages = <String, String>{};

  // Step2 입력값
  final _title = TextEditingController();
  final _capacity = TextEditingController();
  final _placeName = TextEditingController();
  final _placeAddress = TextEditingController();
  final _placeUrl = TextEditingController();
  // 배경음악 — null이면 없음 (bgm.dart 카탈로그의 트랙 id)
  // _bgmAuto: 카테고리+키워드 자동 추천 활성 — 사용자가 직접 선택하면 해제
  String? _bgm;
  bool _bgmAuto = true;
  // 모임 종료 후 처리 — keep(유지) | hide(비공개) | delete7/delete30(자동 삭제+유예)
  String _postEvent = 'keep';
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
    _initialDesc = _description.text;
    _bgm = suggestBgm(_category);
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
    _greetingDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadGallery() async {
    try {
      final images = await fetchAiImages();
      if (mounted) {
        setState(() => _gallery = images.map((e) => e.url).toList());
      }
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
      final cat = _category.replaceAll(RegExp(r'^[^\w가-힣]+'), '');
      req.write(
        jsonEncode({
          'theme': _style,
          'imageStyle': _imageStyle,
          'phrase': phraseParts,
          'title': _title.text.trim(),
          'category': cat,
          'fresh': true,
          'exclude': _candidates,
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

      // 종료 후 처리 — v6 RPC 우선, 미적용 환경은 v5로 폴백
      final (action, graceDays) = switch (_postEvent) {
        'hide' => ('hide', 7),
        'delete7' => ('delete', 7),
        'delete30' => ('delete', 30),
        _ => ('keep', 7),
      };
      final params = <String, dynamic>{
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
        'p_bgm': _bgm,
      };
      dynamic result;
      try {
        result = await client.rpc(
          'create_invitation_v6',
          params: {
            ...params,
            'p_post_event_action': action,
            'p_delete_grace_days': graceDays,
          },
        );
      } catch (_) {
        result = await client.rpc('create_invitation_v5', params: params);
      }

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
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
        _buildStepIndicator(),
        // 하단 단계별 패널
        Expanded(
          child: Container(
            width: double.infinity,
            // 하단 시스템 내비게이션 바(3버튼/제스처) 영역만큼 여백 확보
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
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
      ),
    );
  }

  Widget _buildStepIndicator() {
    final steps = ['모임', '정보', '확인'];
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
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: _step >= 1 ? kYellow : kLine,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          stepItem(1),
          Expanded(
            child: Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: _step >= 2 ? kYellow : kLine,
                borderRadius: BorderRadius.circular(2),
              ),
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

  /// 이미지 매체 선택 칩 — 일러스트/실사 사진
  Widget _imageStyleChip(String value, String label) {
    final selected = _imageStyle == value;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _imageStyle = value;
            // 매체 변경 시 미리보기는 해당 조합의 캐시 이미지로 교체
            _previewImageUrl = _previewImages['$_category|$_style|$value'];
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? kYellow.withValues(alpha: 0.18) : kBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? kYellowDark : kLine,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              color: selected ? kInk : kText,
            ),
          ),
        ),
      ),
    );
  }

  /// 화풍 선택 카드 — 추천 여부와 무관하게 탭하면 _style 변경
  Widget _styleCard(String key, {bool star = false}) {
    final selected = _style == key;
    return InkWell(
      onTap: () {
        setState(() {
          _style = key;
          // 화풍 변경 시 미리보기는 해당 조합의 캐시 이미지로 교체
          _previewImageUrl = _previewImages['$_category|$key|$_imageStyle'];
        });
        _scheduleGreetings();
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
        // 선택 칩 + 탭하면 전체 카테고리 바텀시트 — 상시 공간 절약
        CategoryPicker(
          categories: _categories,
          selected: _category,
          onSelected: (cat) {
            setState(() {
              _category = cat;
              // 테마 변경 시 미리보기는 해당 조합의 캐시 이미지로 교체
              _previewImageUrl =
                  _previewImages['$cat|$_style|$_imageStyle'];
            });
            _scheduleGreetings();
          },
        ),
        const SizedBox(height: 18),
        // 카테고리별 추천 화풍 — 추천을 먼저 보여주고 전체 화풍도 선택 가능
        Text(
          '⭐ $_category 에 어울리는 화풍',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 8),
        // 추천 화풍 — 1줄 가로 스크롤
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: (_recommended[_category] ?? const <String>[]).length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final key =
                  (_recommended[_category] ?? const <String>[])[i];
              return _styleCard(key, star: true);
            },
          ),
        ),
        const SizedBox(height: 8),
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
        const SizedBox(height: 18),
        // 이미지 매체 — 일러스트 / 실사 사진
        const Text(
          '🖼️ 이미지 스타일',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _imageStyleChip('illustration', '🎨 일러스트'),
            const SizedBox(width: 8),
            _imageStyleChip('photo', '📷 실사 사진'),
          ],
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _phrase,
          decoration: fieldDecoration(
            null,
            hint: '예: 삼겹살, 불꽃놀이, 케이크',
          ),
          maxLength: 100,
          onChanged: (_) {
            setState(() {});
            _scheduleGreetings();
          },
        ),
        const SizedBox(height: 16),
        // AI 일러스트 미리보기 — 탭하면 테마+화풍으로 생성
        if (_previewImageUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(kRadiusField),
            child: Image.network(
              _previewImageUrl!,
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '✨ 테마+화풍에 맞게 AI가 생성한 이미지입니다. 실제 초대장 시안은 다음 단계에서 만듭니다.',
            style: TextStyle(color: kSubText, fontSize: 12),
          ),
          const SizedBox(height: 10),
        ],
        if (_previewLoading && _previewImageUrl == null) ...[
          Container(
            height: 160,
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
                    'AI 이미지 생성 중',
                    style: TextStyle(color: kSubText, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          onPressed: _previewLoading
              ? null
              : () => _loadPreviewImage(force: _previewImageUrl != null),
          icon: const Icon(Icons.auto_awesome, color: kSubText, size: 18),
          label: Text(
            _previewLoading
                ? 'AI 이미지 생성 중…'
                : _previewImageUrl != null
                ? 'AI 이미지 다시 생성'
                : 'AI 이미지 미리보기',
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
    );
  }

  // Step2 — 제목/일시/정원/장소 + 💬 안내 메시지(키워드·AI 추천·입력란)
  Widget _buildStep2() {
    final greetings = _greetingList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        // 배경음악 — 선택 사항 (상세 화면에서 방문자가 재생) + 미리듣기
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
        // 모임 종료 후 처리 — 유지/비공개/자동 삭제
        DropdownButtonFormField<String>(
          initialValue: _postEvent,
          decoration: fieldDecoration('모임 종료 후'),
          items: const [
            DropdownMenuItem(
              value: 'keep',
              child: Text('유지 — 그대로 보관'),
            ),
            DropdownMenuItem(
              value: 'hide',
              child: Text('비공개 — 링크 잠금'),
            ),
            DropdownMenuItem(
              value: 'delete7',
              child: Text('자동 삭제 — 종료 후 7일 뒤'),
            ),
            DropdownMenuItem(
              value: 'delete30',
              child: Text('자동 삭제 — 종료 후 30일 뒤'),
            ),
          ],
          onChanged: (v) => setState(() => _postEvent = v ?? 'keep'),
        ),
        const SizedBox(height: 4),
        const Text(
          '모임이 끝난 뒤 초대장을 어떻게 처리할지 선택합니다.',
          style: TextStyle(fontSize: 11, color: kSubText),
        ),
        const SizedBox(height: 14),
        // 💬 안내 메시지 — 만들기 탭과 동일 구성: 키워드 + AI 추천 인사말 + 입력란
        Container(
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
              TextField(
                controller: _phrase,
                decoration: fieldDecoration(
                  '인사말 키워드',
                  hint: '예: 삼겹살, 불꽃놀이, 감성적인 밤',
                ),
                maxLength: 100,
                onChanged: (_) {
                  setState(() {});
                  _scheduleGreetings();
                },
              ),
              const SizedBox(height: 10),
              // AI 추천 인사말 — 인사말 키워드 입력 시에만 표시
              if (_phrase.text.trim().isNotEmpty) ...[
                Row(
                  children: [
                    const Text(
                      '✨ AI 추천 인사말 (탭하여 적용)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const Spacer(),
                    // 다른 추천 문구로 재생성
                    InkWell(
                      onTap: _greetingsLoading
                          ? null
                          : () {
                              setState(() => _greetingAttempt++);
                              _loadGreetings(force: true);
                            },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.refresh,
                              size: 15,
                              color: _greetingsLoading
                                  ? kSubText
                                  : kText,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '다른 추천',
                              style: TextStyle(
                                fontSize: 12,
                                color: _greetingsLoading ? kSubText : kText,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                if (greetings.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 156,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: greetings.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final isSelected = _greetingIndex == idx;
                        return GestureDetector(
                          onTap: () => setState(() {
                            _greetingIndex = idx;
                            _description.text = greetings[idx];
                          }),
                          child: Container(
                            width: 260,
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
                              greetings[idx],
                              style: const TextStyle(fontSize: 12, height: 1.4),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _description,
                decoration: fieldDecoration('안내 메시지'),
                maxLines: 5,
                minLines: 3,
                onChanged: (_) {
                  _descTouched = true;
                  setState(() {});
                },
              ),
            ],
          ),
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
              '생성된 AI 시안',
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
              separatorBuilder: (_, _) => const SizedBox(width: 8),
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
                        errorBuilder: (_, _, _) => Container(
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
              separatorBuilder: (_, _) => const SizedBox(width: 6),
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
                    errorBuilder: (_, _, _) => Container(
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
                if (_step == 1) {
                  _loadGreetings();
                  // 테마 단계 미리보기 이미지를 확인 단계 시안으로 자동 시드 (최초 1회)
                  final pv = _previewImageUrl;
                  if (!_previewSeeded &&
                      pv != null &&
                      !_candidates.contains(pv)) {
                    _previewSeeded = true;
                    _candidates.add(pv);
                    _selected = _candidates.length - 1;
                  }
                }
                setState(() => _step++);
              },
              child: Text(_step == 0 ? '다음: 정보' : 'AI 생성하기'),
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
              _submitting ? '생성 중...' : '만들기',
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
