import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cards.dart';
import '../theme.dart';

/// 한줄카드 — 한 화면: 카드 종류 탭 → AI 인사말 5종 자동 추천 → 선택/다듬기 →
/// [이미지 생성] → [카드 만들기] → 같은 화면 카드+카톡 공유 (수동 버튼).
/// 웹 /card (card-wizard.tsx)와 동일 플로우.
class CardScreen extends StatefulWidget {
  const CardScreen({super.key});

  @override
  State<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends State<CardScreen> {
  static const _kindPhrase = {
    'thanks': 'thank you greeting card, warm flowers and handwriting',
    'celebrate': 'celebration greeting card, confetti and party',
    'farewell': 'farewell greeting card, soft sunset and warm memories',
    'again': 'see you again greeting card, friendly wave and hope',
    'birthday': 'birthday greeting card, cake candles and balloons',
    'holiday': 'korean holiday greeting card, traditional dancheong and persimmon',
    'love': 'love greeting card, soft hearts and flowers',
    'gift': 'gift greeting card, present box and ribbon',
    'sorry': 'apology greeting card, humble and sincere',
    'getwell': 'get well greeting card, flowers and encouragement',
    'wedding': 'wedding greeting card, rings and bouquet',
    'grad': 'graduation greeting card, cap and diploma',
  };

  String _kind = 'thanks';
  final _messageCtrl = TextEditingController();
  String _theme = 'warm';
  String _imageStyle = 'illustration';
  // AI가 메시지/종류에 맞춰 만든 이미지 장면 설명 — generate-image phrase로 사용
  String _imageScene = '';
  String? _imageUrl;
  bool _imgLoading = false;
  // 실사 사진 후보 — /api/pixabay-suggest 결과
  List<CardPhotoPick> _pixPhotos = const [];
  String _pixQuery = '';
  int _pixPage = 1;
  bool _pixLoading = false;
  bool _composing = false;
  String? _composeError;
  List<String> _candidates = const [];
  bool _creating = false;
  String? _error;
  String? _createdUrl;
  int _imgGenId = 0;
  int _composeId = 0;
  // 최초 진입 시 AI 이미지 1회 자동 생성 — 이후는 수동 버튼
  bool _imgAutoGenDone = false;
  // 종류 칩 가로 스크롤 — 끝 전까지 우측 페이드로 '더 있음' 표시
  final _chipsCtrl = ScrollController();
  bool _chipsAtEnd = false;

  @override
  void initState() {
    super.initState();
    _chipsCtrl.addListener(() {
      if (!_chipsCtrl.hasClients) return;
      final p = _chipsCtrl.position;
      final end = p.pixels >= p.maxScrollExtent - 8;
      if (end != _chipsAtEnd) setState(() => _chipsAtEnd = end);
    });
    // 최초 진입 시 기본 종류(감사 인사) 인사말 자동 추천 + 이미지 1회 자동 생성
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _recommend('thanks', null, true),
    );
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    _chipsCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateImage([
    String? kind,
    String? theme,
    String? imageStyle,
    String? scene,
  ]) async {
    final k = kind ?? _kind;
    final t = theme ?? _theme;
    final imgStyle = imageStyle ?? _imageStyle;
    final genId = ++_imgGenId;
    setState(() {
      _imgLoading = true;
      _imageUrl = null;
    });
    final sc = scene ?? _imageScene;
    final phrase = sc.isNotEmpty ? sc : (_kindPhrase[k] ?? '');
    final url = await generateCardImage(
      theme: t,
      imageStyle: imgStyle,
      phrase: phrase.substring(0, phrase.length.clamp(0, 100)),
      title: '${cardKindOf(k).label} 카드',
      category: cardKindOf(k).label,
    );
    if (!mounted || genId != _imgGenId) return;
    setState(() {
      _imgLoading = false;
      _imageUrl = url;
    });
  }

  /// 실사 사진 추천 — 종류+분위기/메시지를 Pixabay 검색 후보로 변환.
  /// more=true면 이전 검색어의 다음 페이지를 기존 후보에 병합.
  Future<void> _suggestPhotos([bool more = false]) async {
    if (_pixLoading) return;
    setState(() => _pixLoading = true);
    final k = cardKindOf(_kind);
    final context = '${k.hint}. ${_messageCtrl.text.trim()}'.trim();
    final r = await suggestCardPhotos(
      category: k.label,
      context: context.length > 200 ? context.substring(0, 200) : context,
      query: more ? _pixQuery : null,
      page: more ? _pixPage + 1 : 1,
    );
    if (!mounted) return;
    setState(() {
      _pixLoading = false;
      if (r.photos.isEmpty) return;
      if (more) {
        final seen = _pixPhotos.map((p) => p.id).toSet();
        _pixPhotos = [
          ..._pixPhotos,
          ...r.photos.where((p) => !seen.contains(p.id)),
        ].take(72).toList();
        _pixPage += 1;
      } else {
        _pixPhotos = r.photos;
        _pixQuery = r.query;
        _pixPage = 1;
      }
    });
  }

  /// AI 인사말 추천 — 카드 종류에 맞는 문구 5종 + 화풍 생성 (종류 탭 시 자동).
  /// hint가 있으면(전하고 싶은 말 박스 내용) 그 내용을 참고해 맞춤 추천.
  Future<void> _recommend([String? kind, String? hint, bool autoImage = false]) async {
    final k = kind ?? _kind;
    final reqId = ++_composeId;
    setState(() {
      _composing = true;
      _composeError = null;
    });
    final d = await composeCardDraft(hint ?? '', cardKind: k);
    if (!mounted || reqId != _composeId) return;
    setState(() => _composing = false);
    final message = d?['message'] as String?;
    if (d == null || message == null || message.trim().isEmpty) {
      setState(() => _composeError = '인사말 추천에 실패했습니다. 잠시 후 다시 시도해주세요.');
      return;
    }
    final kIds = kCardKinds.map((k) => k.id).toSet();
    final newKind = kIds.contains(d['kind']) ? d['kind'] as String : k;
    final theme = d['theme'] as String? ?? 'warm';
    final imageStyle = d['image_style'] == 'photo' ? 'photo' : 'illustration';
    final imageScene = (d['image_scene'] as String? ?? '').trim();
    final rawMsgs = d['messages'];
    final msgs = rawMsgs is List
        ? rawMsgs.whereType<String>().where((m) => m.trim().isNotEmpty).toList()
        : <String>[];
    setState(() {
      _kind = newKind;
      _candidates = msgs;
      _messageCtrl.text = msgs.isNotEmpty ? msgs.first : message;
      _theme = theme;
      _imageStyle = imageStyle;
      _imageScene = imageScene;
      _imageUrl = null;
      _pixPhotos = const [];
      _pixQuery = '';
      _pixPage = 1;
      _error = null;
    });
    // 최초 추천 완료 시에만 이미지 자동 생성 — 응답값을 직접 전달
    // (state 반영 전이라 closure 값 사용)
    if (autoImage && !_imgAutoGenDone) {
      _imgAutoGenDone = true;
      _generateImage(
        newKind,
        theme,
        imageStyle,
        imageScene.isEmpty ? null : imageScene,
      );
    }
  }

  Future<void> _create() async {
    final message = _messageCtrl.text.trim();
    if (message.isEmpty) {
      setState(() => _error = '전하고 싶은 말을 입력해주세요.');
      return;
    }
    // 이미지가 없으면 카톡 공유 시 기본 이미지가 쓰인다고 안내 (웹 card-wizard와 동일)
    if (_imageUrl == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: kCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            '카드 이미지 없음',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            '이미지 없이 만들면 카카오톡으로 공유할 때 기본 이미지가 함께 전송됩니다.\n\n이미지 없이 만들겠습니까?',
            style: TextStyle(fontSize: 13, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('취소'),
            ),
            FilledButton(
              style: primaryButtonStyle(),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('이미지 없이 만들기'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    final url = await createCard(
      kind: _kind,
      message: message,
      imageUrl: _imageUrl,
      theme: _theme,
      imageStyle: _imageStyle,
    );
    if (!mounted) return;
    setState(() {
      _creating = false;
      if (url == null) {
        _error = '카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.';
      } else {
        _createdUrl = url;
      }
    });
    if (url != null) {
      // 만든 카드 로컬 레지스트리 기록 — 목록 '만든 카드'에 표시
      final slug = url.split('/').last;
      await recordCardVisit(slug, cardKindOf(_kind).label, role: 'made');
    }
  }

  void _reset() {
    setState(() {
      _createdUrl = null;
      _kind = 'thanks';
      _messageCtrl.clear();
      _candidates = const [];
      _imageUrl = null;
      _pixPhotos = const [];
      _pixQuery = '';
      _pixPage = 1;
      _imageScene = '';
      _error = null;
    });
    _recommend('thanks');
  }

  Future<void> _share() async {
    final url = _createdUrl;
    if (url == null) return;
    final k = cardKindOf(_kind);
    // 인사말 앞부분을 공유 텍스트에 포함 — 받는 사람이 대화창에서 바로 읽도록
    final msg = _messageCtrl.text.trim();
    final excerpt = msg.length > 100 ? '${msg.substring(0, 100)}…' : msg;
    final body = excerpt.isEmpty
        ? '[Gather] ${k.label} 카드\n$url'
        : '[Gather] ${k.label} 카드\n$excerpt\n\n$url';
    await SharePlus.instance.share(ShareParams(text: body));
  }

  InputDecoration _dec(String label, {String? hint}) => InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: kCard,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kLine),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: kLine),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(kRadiusField),
      borderSide: const BorderSide(color: Color(0xFFFB7185), width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('💌 한줄카드')),
      body: _createdUrl != null ? _buildCreated() : _buildEditor(),
      bottomNavigationBar: _createdUrl == null ? _buildBottomBar() : null,
    );
  }

  /// 생성 완료 — 카드 요약 + 공유/보기/새로만들기 (같은 화면)
  Widget _buildCreated() {
    final k = cardKindOf(_kind);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kLine),
          ),
          child: Column(
            children: [
              Text(k.emoji, style: const TextStyle(fontSize: 32)),
              const SizedBox(height: 6),
              Text(
                '${k.label} 카드가 만들어졌어요',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              if (_imageUrl != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    _imageUrl!,
                    height: 160,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                _messageCtrl.text.trim(),
                style: const TextStyle(fontSize: 13, color: kText, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _share,
            icon: const Text('💬'),
            label: const Text('카카오톡으로 보내기'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFEE500),
              foregroundColor: const Color(0xFF191919),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => launchUrl(
                  Uri.parse(_createdUrl!),
                  mode: LaunchMode.externalApplication,
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: const BorderSide(color: kLine),
                ),
                child: const Text('카드 보기'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _reset,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFB7185),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: const Text('새 카드 만들기'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEditor() {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        const Text(
          '카드 종류를 고르면 AI가 어울리는 인사말 5가지를 추천해드려요',
          style: TextStyle(fontSize: 12, color: kSubText),
        ),
        const SizedBox(height: 12),

        // 카드 종류 — 가로 스크롤 칩 (12종), 우측 페이드로 스크롤 가능 표시
        SizedBox(
          height: 38,
          child: ShaderMask(
            shaderCallback: (rect) {
              if (_chipsAtEnd) {
                return const LinearGradient(
                  colors: [Colors.white, Colors.white],
                ).createShader(rect);
              }
              return LinearGradient(
                colors: [
                  Colors.white,
                  Colors.white.withValues(alpha: 0),
                ],
                stops: const [0.78, 1.0],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ).createShader(rect);
            },
            blendMode: BlendMode.dstIn,
            child: ListView.separated(
            controller: _chipsCtrl,
            scrollDirection: Axis.horizontal,
            itemCount: kCardKinds.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final k = kCardKinds[i];
              final selected = _kind == k.id;
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  setState(() {
                    _kind = k.id;
                    _candidates = const [];
                    _messageCtrl.clear();
                    _imageUrl = null;
                    _pixPhotos = const [];
                    _pixQuery = '';
                    _pixPage = 1;
                    _imageScene = '';
                  });
                  _recommend(k.id);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFFFFF1F2) : kCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFFFB7185)
                          : const Color(0xFFE5E0D8),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(k.emoji, style: const TextStyle(fontSize: 14)),
                      const SizedBox(width: 4),
                      Text(
                        k.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? const Color(0xFF9F1239)
                              : kSubText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, left: 2),
          child: Text(
            cardKindOf(_kind).hint,
            style: const TextStyle(fontSize: 11, color: kSubText),
          ),
        ),
        const SizedBox(height: 4),

        // AI 추천 상태 — 종류 탭 시 자동으로 인사말 5종 표시
        if (_composing)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'AI가 인사말을 쓰고 있어요…',
              style: TextStyle(fontSize: 12, color: kSubText),
            ),
          ),
        if (_composeError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              _composeError!,
              style: const TextStyle(fontSize: 12, color: kDanger),
            ),
          ),
        const SizedBox(height: 8),

        // AI 인사말 후보 — 탭하면 메시지 필드에 선택
        if (_candidates.isNotEmpty) ...[
          const Text(
            '마음에 드는 인사말을 골라보세요',
            style: TextStyle(fontSize: 12, color: kSubText),
          ),
          const SizedBox(height: 6),
          ..._candidates.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () => setState(() => _messageCtrl.text = m),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _messageCtrl.text == m
                        ? const Color(0xFFFFF1F2)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _messageCtrl.text == m
                          ? const Color(0xFFFDA4AF)
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                  child: Text(
                    m,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: _messageCtrl.text == m
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: const Color(0xFF1F2937),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '전하고 싶은 말',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _messageCtrl.text.isEmpty
                      ? null
                      : () => setState(() => _messageCtrl.clear()),
                  child: const Text(
                    '↺ 다시쓰기',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kSubText,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _composing
                      ? null
                      : () => _recommend(null, _messageCtrl.text.trim()),
                  child: Text(
                    _composing ? '추천 중…' : '✨ AI 추천',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFB7185),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        TextField(
          controller: _messageCtrl,
          maxLines: 5,
          decoration: _dec(
            '',
            hint: '후보를 고르거나 하고 싶은 내용을 적어주세요',
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          '하고 싶은 내용을 적고 ✨ AI 추천을 누르면 그 내용을 참고해 인사말을 다시 추천해드려요',
          style: TextStyle(fontSize: 11, color: kSubText, height: 1.4),
        ),
        const SizedBox(height: 10),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '카드 이미지',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: _pixLoading ? null : _suggestPhotos,
                  child: Text(
                    _pixLoading ? '검색 중…' : '🖼️ 실사',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kSubText,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _imgLoading ? null : _generateImage,
                  child: Text(
                    _imgLoading
                        ? '생성 중…'
                        : _imageUrl != null
                        ? '↻ 다시 만들기'
                        : '✨ 이미지 만들기',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFB7185),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (_imgLoading)
          Container(
            height: 180,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kLine),
            ),
            child: const Text(
              'AI가 이미지를 그리고 있어요…',
              style: TextStyle(fontSize: 12, color: kSubText),
            ),
          )
        else if (_imageUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              _imageUrl!,
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          )
        else
          Container(
            height: 180,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kLine),
            ),
            child: const Text(
              '이미지 없이도 만들 수 있어요',
              style: TextStyle(fontSize: 12, color: kSubText),
            ),
          ),
        if (_pixPhotos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '실사 사진 후보 — 탭하면 선택돼요',
                        style: TextStyle(fontSize: 11, color: kSubText),
                      ),
                    ),
                    if (_pixQuery.isNotEmpty)
                      GestureDetector(
                        onTap: _pixLoading ? null : () => _suggestPhotos(true),
                        child: Text(
                          _pixLoading ? '불러오는 중…' : '↻ 더 보기',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFB7185),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pixPhotos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, i) {
                      final p = _pixPhotos[i];
                      final sel = _imageUrl == p.full;
                      return GestureDetector(
                        onTap: () => setState(() => _imageUrl = p.full),
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: sel
                                  ? const Color(0xFFFB7185)
                                  : kLine,
                              width: sel ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.network(
                            p.thumb,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const SizedBox.shrink(),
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
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 12, color: kDanger),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: kCard,
        border: Border(top: BorderSide(color: kLine)),
      ),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _creating ? null : _create,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFB7185),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          child: Text(
            _creating ? '만드는 중…' : '💌 카드 만들기',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}
