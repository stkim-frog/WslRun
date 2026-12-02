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

/// 모임일까지 남은 일수 (지남/오늘이면 0 이하)
int daysUntil(String? iso) {
  final dt = DateTime.tryParse(iso ?? '')?.toLocal();
  if (dt == null) return -999;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final eventDay = DateTime(dt.year, dt.month, dt.day);
  return eventDay.difference(today).inDays;
}

/// 초대장 조회 성공 시 최근 목록에 저장 (ref+제목, 최신순 10개)
Future<void> recordRecentInvitation(String ref, String title) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recent_invites');
    final list = raw == null
        ? <Map<String, String>>[]
        : (jsonDecode(raw) as List)
              .map((e) => Map<String, String>.from(e as Map))
              .toList();
    list.removeWhere((e) => e['ref'] == ref);
    list.insert(0, {'ref': ref, 'title': title});
    await prefs.setString('recent_invites', jsonEncode(list.take(10).toList()));
  } catch (_) {}
}

/// 응답에 사용한 이름 저장 (추천 기능용, 최신순 20개)
Future<void> recordRespondedName(String name) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('responded_names');
    final list = raw == null
        ? <String>[]
        : List<String>.from(jsonDecode(raw) as List);
    list.remove(name);
    list.insert(0, name);
    await prefs.setString(
      'responded_names',
      jsonEncode(list.take(20).toList()),
    );
  } catch (_) {}
}

/// 응답에 사용한 이름 목록 조회
Future<List<String>> getRespondedNames() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('responded_names');
    if (raw == null) return const [];
    return List<String>.from(jsonDecode(raw) as List);
  } catch (_) {
    return const [];
  }
}
