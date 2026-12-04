import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 공유 링크 base URL — 웹 초대장 페이지 (`/i/<id>`)
const siteUrl = String.fromEnvironment(
  'SITE_URL',
  defaultValue: 'https://www.wslrun.duckdns.org',
);

final uuidRe = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// 입력값에서 초대장 코드/UUID 추출 (전체 URL 붙여넣기 지원)
String extractRef(String input) {
  var s = input.trim();
  final uri = Uri.tryParse(s);
  if (uri != null && uri.pathSegments.isNotEmpty) {
    s = uri.pathSegments.last;
  }
  return s;
}

/// '2026. 12. 6 (일) 19:00' 형식으로 포맷 (기기 로컬 시간)
String formatEventAt(String? iso) {
  if (iso == null) return '';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return '';
  const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '${dt.year}. ${dt.month}. ${dt.day} (${weekdays[dt.weekday % 7]}) $hh:$mm';
}

/// 카카오톡 대량전송용 인사말 기본 템플릿 — 링크 자동 포함, 사용자 수정 가능 (REQ-035 ⑰)
/// 관리자 화면·상세 화면(만든 사람)에서 공용
String buildShareMessage(Map<String, dynamic> inv, String fallbackRef) {
  final ref = (inv['slug'] ?? fallbackRef) as String;
  final link = '$siteUrl/i/$ref/r/$ref';
  final lines = <String>[
    '${inv['title'] ?? '모임'} 초대합니다!',
    '',
    '일시: ${formatEventAt(inv['event_at'] as String?)}',
    if ((inv['place_name'] as String?)?.isNotEmpty ?? false)
      '장소: ${inv['place_name']}',
    if ((inv['description'] as String?)?.isNotEmpty ?? false)
      '안내: ${inv['description']}',
    '',
    '초대장: $link',
    '',
    '참석 여부를 알려주세요 🙏',
  ];
  return lines.join('\n');
}

/// 모임일까지 남은 일수 (지남/오늘이면 0 이하)
int daysUntil(String? iso) {
  final dt = DateTime.tryParse(iso ?? '')?.toLocal();
  if (dt == null) return -999;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final eventDay = DateTime(dt.year, dt.month, dt.day);
  return eventDay.difference(today).inDays;
}

/// 폐쇄형 목록 — 기기 로컬 레지스트리 (REQ-035)
/// "내가 만든/받은" 초대장만 기록. 서버에는 아무것도 안 올라감.
/// - received: 링크 열람 즉시 자동 저장 (개별 숨기기 가능)
/// - made: 초대장 생성 시 기록
class InviteRegistryEntry {
  InviteRegistryEntry({
    required this.ref,
    required this.title,
    required this.role,
    required this.at,
    this.hidden = false,
  });

  final String ref;
  final String title;
  final String role; // 'made' | 'received'
  final int at; // epoch ms
  final bool hidden; // 목록에서 숨김 — 복원 가능

  Map<String, dynamic> toJson() => {
    'ref': ref,
    'title': title,
    'role': role,
    'at': at,
    'hidden': hidden,
  };

  static InviteRegistryEntry? fromJson(Map<String, dynamic> j) {
    final ref = j['ref'] as String?;
    if (ref == null || ref.isEmpty) return null;
    return InviteRegistryEntry(
      ref: ref,
      title: j['title'] as String? ?? '',
      role: j['role'] as String? ?? 'received',
      at: (j['at'] as num?)?.toInt() ?? 0,
      hidden: j['hidden'] == true,
    );
  }
}

const _registryKey = 'invite_registry';
const _registryMax = 100;

Future<List<InviteRegistryEntry>> getRegistry() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_registryKey);
    // 빈/미존재 시 growable 리스트 반환 — const []는 수정 불가라
    // recordRegistryVisit의 removeWhere/insert가 예외를 던져 기록이 영구 실패했음
    if (raw == null) return <InviteRegistryEntry>[];
    return (jsonDecode(raw) as List)
        .map((e) => InviteRegistryEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .whereType<InviteRegistryEntry>()
        .toList();
  } catch (_) {
    return <InviteRegistryEntry>[];
  }
}

Future<void> _saveRegistry(List<InviteRegistryEntry> entries) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    _registryKey,
    jsonEncode(entries.map((e) => e.toJson()).toList()),
  );
}

/// 링크 열람/생성 시 기록 — 같은 ref는 role 승격(made>received) + 최신순
Future<void> recordRegistryVisit(
  String ref,
  String title, {
  String role = 'received',
}) async {
  if (ref.isEmpty) return;
  try {
    final list = await getRegistry();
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
      InviteRegistryEntry(
        ref: ref,
        title: title,
        role: effectiveRole,
        at: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await _saveRegistry(list.take(_registryMax).toList());
  } catch (_) {}
}

/// 보관함에서 개별 숨기기/복원 — 서버 데이터는 건드리지 않음
/// 숨김은 soft-delete: 항목을 지우지 않고 hidden 플래그만 설정해 복원 가능
Future<void> setRegistryHidden(String ref, bool hidden) async {
  try {
    final list = await getRegistry();
    final i = list.indexWhere((e) => e.ref == ref);
    if (i < 0) return;
    final e = list[i];
    list[i] = InviteRegistryEntry(
      ref: e.ref,
      title: e.title,
      role: e.role,
      at: e.at,
      hidden: hidden,
    );
    await _saveRegistry(list);
  } catch (_) {}
}

/// 레지스트리에서 완전 삭제 — 서버에서 삭제된 항목 정리용
Future<void> removeRegistryEntry(String ref) async {
  try {
    final list = await getRegistry();
    list.removeWhere((e) => e.ref == ref);
    await _saveRegistry(list);
  } catch (_) {}
}
