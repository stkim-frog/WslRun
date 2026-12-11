import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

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
  CardKindInfo('celebrate', '축하', '🎉', '합격·승진 등 기쁜 소식을 축하해요'),
  CardKindInfo('farewell', '작별 인사', '💌', '떠나는 분께 아쉬움과 감사를 전해요'),
  CardKindInfo('again', '다시 만나요', '👋', '헤어졌다가 다시 만날 때 인사를 나눠요'),
  CardKindInfo('birthday', '생일', '🎂', '생일을 맞은 분께 축하와 소원을 전해요'),
  CardKindInfo('holiday', '명절', '🧧', '추석·설날 등 명절 덕담을 전해요'),
  CardKindInfo('love', '사랑해요', '💕', '좋아하는 사람에게 마음을 전해요'),
  CardKindInfo('gift', '선물', '🎁', '선물을 받은 분께 감사와 기쁨을 전해요'),
  CardKindInfo('sorry', '사과', '🙇', '잘못한 일을 진심으로 사과해요'),
  CardKindInfo('getwell', '쾌유·응원', '🌷', '아픈 분께 쾌유와 응원을 전해요'),
  CardKindInfo('wedding', '결혼', '💍', '결혼하는 분께 축하와 덕담을 전해요'),
  CardKindInfo('grad', '입학·졸업', '🎓', '입학·졸업을 축하하고 격려해요'),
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
    this.created,
    this.shareCount = 0,
  });

  final String slug;
  final String kind;
  final String message;
  final String? recipient;
  final String? sender;
  final String? imageUrl;
  final int? created; // epoch ms
  final int shareCount;

  String get url => '$siteUrl/c/${Uri.encodeComponent(slug)}';

  factory CardRecord.fromJson(Map<String, dynamic> j) => CardRecord(
    slug: j['slug'] as String? ?? '',
    kind: j['kind'] as String? ?? '',
    message: j['message'] as String? ?? '',
    recipient: j['recipient'] as String?,
    sender: j['sender'] as String?,
    imageUrl: j['image_url'] as String?,
    created: (j['created'] as num?)?.toInt(),
    shareCount: (j['share_count'] as num?)?.toInt() ?? 0,
  );
}

/// 한줄카드 AI 인사말 추천 — POST /api/ai-compose {text, kind:'card', card_kind}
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

/// 카드 조회 — GET /api/cards/SLUG → CardRecord (없으면 null)
Future<CardRecord?> getCard(String slug) async {
  try {
    final client = HttpClient();
    final req = await client.getUrl(
      Uri.parse('$siteUrl/api/cards/${Uri.encodeComponent(slug)}'),
    );
    final res = await req.close().timeout(const Duration(seconds: 15));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    final c = j['card'];
    return j['ok'] == true && c is Map<String, dynamic>
        ? CardRecord.fromJson(c)
        : null;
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

/// 카드용 AI 이미지 생성 — /api/generate-image (감성초대과 동일 API)
Future<String?> generateCardImage({
  required String theme,
  required String imageStyle,
  required String phrase,
  required String title,
  required String category,
  String purpose = 'card',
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
        'purpose': purpose,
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

/// 카드 실사 사진 후보 1건 — /api/pixabay-suggest 응답 항목
class CardPhotoPick {
  const CardPhotoPick({
    required this.id,
    required this.thumb,
    required this.full,
  });
  final int id;
  final String thumb;
  final String full;
}

/// 카드용 실사 사진 추천 — POST /api/pixabay-suggest {category, context, query?, page?}
/// 종류 라벨+분위기/메시지를 Pixabay 검색 후보로 변환.
/// query가 있으면 LLM 생략하고 해당 검색어의 page 페이지를 반환 (더 보기용).
/// 반환 photos는 최대 24장.
Future<({List<CardPhotoPick> photos, String query})> suggestCardPhotos({
  required String category,
  required String context,
  String? query,
  int page = 1,
}) async {
  try {
    final client = HttpClient();
    final req = await client.postUrl(
      Uri.parse('$siteUrl/api/pixabay-suggest'),
    );
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'category': category,
        'context': context,
        if (query != null && query.isNotEmpty) 'query': query,
        'page': page,
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 60));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return (photos: const <CardPhotoPick>[], query: '');
    final j = jsonDecode(body) as Map<String, dynamic>;
    if (j['ok'] != true) return (photos: const <CardPhotoPick>[], query: '');
    final raw = j['photos'];
    if (raw is! List) return (photos: const <CardPhotoPick>[], query: '');
    final photos = raw
        .whereType<Map>()
        .map(
          (m) => CardPhotoPick(
            id: (m['id'] as num?)?.toInt() ?? 0,
            thumb: m['thumb'] as String? ?? '',
            full: m['full'] as String? ?? '',
          ),
        )
        .where((p) => p.full.isNotEmpty)
        .toList();
    return (photos: photos, query: j['query'] as String? ?? '');
  } catch (_) {
    return (photos: const <CardPhotoPick>[], query: '');
  }
}

/// 인사 카드 — 기기 로컬 레지스트리 (util.dart의 invite_registry와 동일 패턴)
/// "내가 만든/받은" 카드만 기록. 서버에는 아무것도 안 올라감.
/// - received: 카드 링크 열람 시 자동 저장
/// - made: 카드 생성 시 기록
class CardRegistryEntry {
  CardRegistryEntry({
    required this.ref,
    required this.title,
    required this.role,
    required this.at,
    this.hidden = false,
  });

  final String ref; // card slug
  final String title;
  final String role; // 'made' | 'received'
  final int at; // epoch ms
  final bool hidden;

  Map<String, dynamic> toJson() => {
    'ref': ref,
    'title': title,
    'role': role,
    'at': at,
    'hidden': hidden,
  };

  static CardRegistryEntry? fromJson(Map<String, dynamic> j) {
    final ref = j['ref'] as String?;
    if (ref == null || ref.isEmpty) return null;
    return CardRegistryEntry(
      ref: ref,
      title: j['title'] as String? ?? '',
      role: j['role'] as String? ?? 'received',
      at: (j['at'] as num?)?.toInt() ?? 0,
      hidden: j['hidden'] == true,
    );
  }
}

const _cardRegistryKey = 'card_registry';
const _cardRegistryMax = 100;

Future<List<CardRegistryEntry>> getCardRegistry() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cardRegistryKey);
    if (raw == null) return <CardRegistryEntry>[];
    return (jsonDecode(raw) as List)
        .map(
          (e) => CardRegistryEntry.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .whereType<CardRegistryEntry>()
        .toList();
  } catch (_) {
    return <CardRegistryEntry>[];
  }
}

Future<void> _saveCardRegistry(List<CardRegistryEntry> entries) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    _cardRegistryKey,
    jsonEncode(entries.map((e) => e.toJson()).toList()),
  );
}

/// 카드 열람/생성 시 기록 — 같은 slug는 role 승격(made>received) + 최신순
Future<void> recordCardVisit(
  String ref,
  String title, {
  String role = 'received',
}) async {
  if (ref.isEmpty) return;
  try {
    final list = await getCardRegistry();
    String? prevRole;
    for (final e in list) {
      if (e.ref == ref) {
        prevRole = e.role;
        break;
      }
    }
    final effectiveRole =
        role == 'made' || prevRole == 'made' ? 'made' : 'received';
    list.removeWhere((e) => e.ref == ref);
    list.insert(
      0,
      CardRegistryEntry(
        ref: ref,
        title: title,
        role: effectiveRole,
        at: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await _saveCardRegistry(list.take(_cardRegistryMax).toList());
  } catch (_) {}
}

/// 카드 목록에서 숨기기/복원 — 서버 데이터는 건드리지 않음
Future<void> setCardRegistryHidden(String ref, bool hidden) async {
  try {
    final list = await getCardRegistry();
    final i = list.indexWhere((e) => e.ref == ref);
    if (i < 0) return;
    final e = list[i];
    list[i] = CardRegistryEntry(
      ref: e.ref,
      title: e.title,
      role: e.role,
      at: e.at,
      hidden: hidden,
    );
    await _saveCardRegistry(list);
  } catch (_) {}
}

/// 카드 레지스트리에서 완전 삭제
Future<void> removeCardRegistryEntry(String ref) async {
  try {
    final list = await getCardRegistry();
    list.removeWhere((e) => e.ref == ref);
    await _saveCardRegistry(list);
  } catch (_) {}
}
