import 'dart:convert';
import 'dart:io';

import 'util.dart';

/// 인사 카드(감사·축하·작별 등) — 웹 /card, `/c/<slug>`와 연동.
/// 저장소는 api-usage/cards-index.json (web/src/lib/cards.ts와 동일 스키마).
class CardKindInfo {
  const CardKindInfo(this.id, this.label, this.emoji, this.hint);
  final String id;
  final String label;
  final String emoji;
  final String hint;
}

const kCardKinds = <CardKindInfo>[
  CardKindInfo('thanks', '감사 인사', '💐', '도움을 주신 분께 고마움을 전해요'),
  CardKindInfo('celebrate', '축하', '🎉', '합격·승진·결혼 등 기쁜 소식을 축하해요'),
  CardKindInfo('farewell', '작별 인사', '💌', '떠나는 분께 아쉬움과 감사를 전해요'),
  CardKindInfo('again', '다시 만나요', '👋', '헤어졌다가 다시 만날 때 인사를 나눠요'),
];

CardKindInfo cardKindOf(String id) =>
    kCardKinds.firstWhere((k) => k.id == id, orElse: () => kCardKinds.first);

class CardRecord {
  const CardRecord({
    required this.slug,
    required this.kind,
    required this.message,
    this.recipient,
    this.sender,
    this.imageUrl,
  });

  final String slug;
  final String kind;
  final String message;
  final String? recipient;
  final String? sender;
  final String? imageUrl;

  String get url => '$siteUrl/c/${Uri.encodeComponent(slug)}';

  factory CardRecord.fromJson(Map<String, dynamic> j) => CardRecord(
    slug: j['slug'] as String? ?? '',
    kind: j['kind'] as String? ?? '',
    message: j['message'] as String? ?? '',
    recipient: j['recipient'] as String?,
    sender: j['sender'] as String?,
    imageUrl: j['image_url'] as String?,
  );
}

/// 한줄카드장 AI 인사말 추천 — POST /api/ai-compose {text, kind:'card', card_kind}
/// text는 선택적 힌트, card_kind(종류 id)로 해당 분위기의 인사말 생성
Future<Map<String, dynamic>?> composeCardDraft(
  String text, {
  String? cardKind,
}) async {
  try {
    final client = HttpClient();
    final req = await client.postUrl(Uri.parse('$siteUrl/api/ai-compose'));
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'text': text,
        'kind': 'card',
        'card_kind': ?cardKind,
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 60));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    if (j['ok'] != true) return null;
    final d = j['data'];
    return d is Map<String, dynamic> ? d : null;
  } catch (_) {
    return null;
  }
}

/// 카드 생성 — POST /api/cards → 생성된 카드 URL (`/c/<slug>` 전체 URL)
Future<String?> createCard({
  required String kind,
  String? recipient,
  String? sender,
  required String message,
  String? imageUrl,
  String? theme,
  String? imageStyle,
}) async {
  try {
    final client = HttpClient();
    final req = await client.postUrl(Uri.parse('$siteUrl/api/cards'));
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'kind': kind,
        'recipient': recipient,
        'sender': sender,
        'message': message,
        'image_url': imageUrl,
        'theme': theme,
        'image_style': imageStyle,
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 30));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    final path = j['url'] as String?;
    if (j['ok'] != true || path == null) return null;
    return '$siteUrl$path';
  } catch (_) {
    return null;
  }
}

/// 카드용 AI 이미지 생성 — /api/generate-image (감성초대장과 동일 API)
Future<String?> generateCardImage({
  required String theme,
  required String imageStyle,
  required String phrase,
  required String title,
  required String category,
}) async {
  try {
    final client = HttpClient();
    final req = await client.postUrl(
      Uri.parse('$siteUrl/api/generate-image'),
    );
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'theme': theme,
        'imageStyle': imageStyle,
        'phrase': phrase,
        'title': title,
        'category': category,
        'fresh': true,
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 120));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    final url = j['url'] as String?;
    return j['ok'] == true && url != null ? url : null;
  } catch (_) {
    return null;
  }
}
