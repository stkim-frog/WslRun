import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cards.dart';
import '../theme.dart';

/// 인사 카드 만들기 — 감사/축하/작별/다시만나요 4종.
/// 웹 /card 마법사와 동일 흐름, 결과물은 `/c/<slug>` 공개 카드 페이지.
class CardScreen extends StatefulWidget {
  const CardScreen({super.key});

  @override
  State<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends State<CardScreen> {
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

  static const _imageStyles = {
    'illustration': '🎨 일러스트',
    'photo': '📷 실사 사진',
  };

  static const _kindPhrase = {
    'thanks': 'thank you greeting card, warm flowers and handwriting',
    'celebrate': 'celebration greeting card, confetti and party',
    'farewell': 'farewell greeting card, soft sunset and warm memories',
    'again': 'see you again greeting card, friendly wave and hope',
  };

  String _kind = 'thanks';
  final _recipientCtrl = TextEditingController();
  final _senderCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  String _style = 'warm';
  String _imageStyle = 'illustration';
  String? _imageUrl;
  bool _imgLoading = false;
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _recipientCtrl.dispose();
    _senderCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateImage() async {
    setState(() {
      _imgLoading = true;
      _error = null;
    });
    final url = await generateCardImage(
      theme: _style,
      imageStyle: _imageStyle,
      phrase: _kindPhrase[_kind] ?? '',
      title: '${cardKindOf(_kind).label} 카드',
      category: cardKindOf(_kind).label,
    );
    if (!mounted) return;
    setState(() {
      _imgLoading = false;
      if (url == null) {
        _error = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.';
      } else {
        _imageUrl = url;
      }
    });
  }

  Future<void> _create() async {
    final message = _messageCtrl.text.trim();
    if (message.isEmpty) {
      setState(() => _error = '전하고 싶은 말을 입력해주세요.');
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    final kind = cardKindOf(_kind);
    final url = await createCard(
      kind: _kind,
      recipient: _recipientCtrl.text.trim().isEmpty
          ? null
          : _recipientCtrl.text.trim(),
      sender: _senderCtrl.text.trim().isEmpty ? null : _senderCtrl.text.trim(),
      message: message,
      imageUrl: _imageUrl,
      theme: _style,
      imageStyle: _imageStyle,
    );
    if (!mounted) return;
    setState(() => _creating = false);
    if (url == null) {
      setState(() => _error = '카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.');
      return;
    }
    _showCreated(url, kind);
  }

  void _showCreated(String url, CardKindInfo kind) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${kind.emoji} 카드가 만들어졌어요'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('링크를 공유하면 상대방이 카드를 볼 수 있어요.'),
            const SizedBox(height: 8),
            SelectableText(
              url,
              style: const TextStyle(fontSize: 11, color: kSubText),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('닫기'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
            child: const Text('카드 보기'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final k = cardKindOf(_kind);
              final recipient = _recipientCtrl.text.trim();
              await SharePlus.instance.share(
                ShareParams(
                  text:
                      '[Gather] ${recipient.isNotEmpty ? '$recipient님께 ' : ''}${k.label} 카드\n$url',
                ),
              );
            },
            child: const Text('공유하기'),
          ),
        ],
      ),
    );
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
      borderSide: const BorderSide(color: kYellow, width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('💌 카드 만들기')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                16 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              children: [
                const Text(
                  '모임 초대가 아닌, 마음을 전하는 인사 카드예요',
                  style: TextStyle(fontSize: 12, color: kSubText),
                ),
                const SizedBox(height: 14),

                // 카드 종류 — 2x2
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.6,
                  children: [
                    for (final k in kCardKinds)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _kind = k.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _kind == k.id ? const Color(0xFFFFF1F2) : kCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _kind == k.id
                                  ? const Color(0xFFFB7185)
                                  : kLine,
                              width: _kind == k.id ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${k.emoji} ${k.label}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: kInk,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                k.hint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: kSubText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // 받는 사람 / 보낸 사람
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _recipientCtrl,
                        decoration: _dec('받는 사람 (선택)', hint: '예: 지현님'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _senderCtrl,
                        decoration: _dec('보낸 사람 (선택)', hint: '예: 철수'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 메시지
                TextField(
                  controller: _messageCtrl,
                  maxLines: 5,
                  decoration: _dec(
                    '전하고 싶은 말 *',
                    hint: switch (_kind) {
                      'thanks' => '그동안 정말 고마웠어요. 덕분에 큰 힘이 되었습니다.',
                      'celebrate' => '축하해요! 정말 기쁜 소식이네요.',
                      'farewell' => '아쉽지만 새로운 출발을 응원합니다.',
                      _ => '언젠가 다시 만나요. 그때까지 잘 지내요.',
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // 분위기 — 가로 스크롤 칩
                const Text(
                  '카드 분위기',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _styles.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, i) {
                      final e = _styles.entries.elementAt(i);
                      final sel = _style == e.key;
                      return ChoiceChip(
                        label: Text(e.value),
                        selected: sel,
                        onSelected: (_) => setState(() {
                          _style = e.key;
                          _imageUrl = null;
                        }),
                        selectedColor: const Color(0xFFFFF1F2),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                          color: sel ? const Color(0xFF9F1239) : kSubText,
                        ),
                        side: BorderSide(
                          color: sel ? const Color(0xFFFB7185) : kLine,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),

                // 이미지 매체
                Row(
                  children: [
                    for (final e in _imageStyles.entries)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: OutlinedButton(
                            onPressed: () => setState(() {
                              _imageStyle = e.key;
                              _imageUrl = null;
                            }),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: _imageStyle == e.key
                                  ? const Color(0xFFFFF1F2)
                                  : kCard,
                              side: BorderSide(
                                color: _imageStyle == e.key
                                    ? const Color(0xFFFB7185)
                                    : kLine,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            child: Text(
                              e.value,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _imageStyle == e.key
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: _imageStyle == e.key
                                    ? const Color(0xFF9F1239)
                                    : kSubText,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // 이미지 생성
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _imgLoading ? null : _generateImage,
                    icon: const Text('✨'),
                    label: Text(
                      _imgLoading
                          ? '이미지 생성 중…'
                          : _imageUrl != null
                          ? '↻ 다른 이미지로 바꾸기'
                          : 'AI 이미지 만들기',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFB7185),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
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
                if (_imageUrl != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      _imageUrl!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 하단 만들기 버튼
          Container(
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
          ),
        ],
      ),
    );
  }
}
