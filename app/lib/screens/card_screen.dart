import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cards.dart';
import '../theme.dart';

/// 한줄카드장 — 한 줄 입력 → AI가 카드 초안(종류/문구/화풍) 생성 →
/// 미리보기에서 종류·문구 수정 가능 → 만들기 → 공유.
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
  };

  static const _examples = [
    '팀장님께 그동안 도와주셔서 감사하다고 전하고 싶어',
    '친구가 자격증에 합격했대, 축하해주고 싶어',
    '퇴사하는 동료에게 아쉬움과 감사를 전하고 싶어',
  ];

  bool _preview = false;
  final _textCtrl = TextEditingController();
  bool _composing = false;
  String? _composeError;

  String _kind = 'thanks';
  final _recipientCtrl = TextEditingController();
  final _senderCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  String _theme = 'warm';
  String _imageStyle = 'illustration';
  String? _imageUrl;
  bool _imgLoading = false;
  bool _creating = false;
  String? _error;
  int _imgGenId = 0;

  @override
  void dispose() {
    _textCtrl.dispose();
    _recipientCtrl.dispose();
    _senderCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateImage([
    String? kind,
    String? theme,
    String? imageStyle,
  ]) async {
    final k = kind ?? _kind;
    final t = theme ?? _theme;
    final imgStyle = imageStyle ?? _imageStyle;
    final genId = ++_imgGenId;
    setState(() {
      _imgLoading = true;
      _imageUrl = null;
    });
    final url = await generateCardImage(
      theme: t,
      imageStyle: imgStyle,
      phrase: (_kindPhrase[k] ?? '').substring(
        0,
        (_kindPhrase[k] ?? '').length.clamp(0, 100),
      ),
      title: '${cardKindOf(k).label} 카드',
      category: cardKindOf(k).label,
    );
    if (!mounted || genId != _imgGenId) return;
    setState(() {
      _imgLoading = false;
      _imageUrl = url;
    });
  }

  Future<void> _compose() async {
    final input = _textCtrl.text.trim();
    if (input.isEmpty || _composing) return;
    setState(() {
      _composing = true;
      _composeError = null;
    });
    final d = await composeCardDraft(input);
    if (!mounted) return;
    setState(() => _composing = false);
    final message = d?['message'] as String?;
    if (d == null || message == null || message.trim().isEmpty) {
      setState(() => _composeError = '카드 초안 생성에 실패했습니다. 잠시 후 다시 시도해주세요.');
      return;
    }
    final kIds = kCardKinds.map((k) => k.id).toSet();
    final kind = kIds.contains(d['kind']) ? d['kind'] as String : 'thanks';
    final theme = d['theme'] as String? ?? 'warm';
    final imageStyle = d['image_style'] == 'photo' ? 'photo' : 'illustration';
    setState(() {
      _preview = true;
      _kind = kind;
      _recipientCtrl.text = (d['recipient'] as String?) ?? '';
      _senderCtrl.text = (d['sender'] as String?) ?? '';
      _messageCtrl.text = message;
      _theme = theme;
      _imageStyle = imageStyle;
      _error = null;
    });
    _generateImage(kind, theme, imageStyle);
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
      theme: _theme,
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
      borderSide: const BorderSide(color: Color(0xFFFB7185), width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('💌 한줄카드장')),
      body: !_preview ? _buildInput() : _buildPreview(),
      bottomNavigationBar: _preview ? _buildBottomBar() : null,
    );
  }

  Widget _buildInput() {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        const Text(
          '한 줄만 적으면 AI가 인사 카드를 완성해드려요',
          style: TextStyle(fontSize: 12, color: kSubText),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _textCtrl,
          maxLines: 4,
          maxLength: 300,
          decoration: _dec(
            '누구에게, 무슨 말을 전할지 한 줄로',
            hint: '예: 퇴사하는 동료 지현님께 그동안 감사했다고 전하고 싶어',
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final ex in _examples)
              ActionChip(
                label: Text(
                  ex.length > 22 ? '${ex.substring(0, 22)}…' : ex,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF9F1239)),
                ),
                backgroundColor: const Color(0xFFFFF1F2),
                side: const BorderSide(color: Color(0xFFFBCFE8)),
                onPressed: () => setState(() => _textCtrl.text = ex),
              ),
          ],
        ),
        if (_composeError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _composeError!,
              style: const TextStyle(fontSize: 12, color: kDanger),
            ),
          ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _composing || _textCtrl.text.trim().isEmpty
                ? null
                : _compose,
            icon: const Text('✨'),
            label: Text(
              _composing ? 'AI가 카드를 그리고 있어요…' : '카드 초안 만들기',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFB7185),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreview() {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        // 카드 종류 — AI 판별 결과, 탭하면 이미지도 재생성
        const Text(
          '카드 종류',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 0.85,
          children: [
            for (final k in kCardKinds)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  setState(() => _kind = k.id);
                  _generateImage(k.id, _theme, _imageStyle);
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: _kind == k.id ? const Color(0xFFFFF1F2) : kCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _kind == k.id
                          ? const Color(0xFFFB7185)
                          : kLine,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(k.emoji, style: const TextStyle(fontSize: 18)),
                      const SizedBox(height: 2),
                      Text(
                        k.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _kind == k.id
                              ? const Color(0xFF9F1239)
                              : kSubText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),

        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _recipientCtrl,
                decoration: _dec('받는 사람', hint: '예: 지현님'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _senderCtrl,
                decoration: _dec('보낸 사람', hint: '예: 철수'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        TextField(
          controller: _messageCtrl,
          maxLines: 5,
          decoration: _dec('전하고 싶은 말'),
        ),
        const SizedBox(height: 14),

        // 카드 이미지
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
      child: Row(
        children: [
          OutlinedButton(
            onPressed: () => setState(() => _preview = false),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 13,
              ),
              side: const BorderSide(color: kLine),
            ),
            child: const Text('다시 쓰기'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: _creating ? null : _create,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFB7185),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                _creating ? '만드는 중…' : '💌 카드 만들기',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
