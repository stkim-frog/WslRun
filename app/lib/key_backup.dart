import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// 키 백업/내보내기 — Phase 1 필수 (REQ-035 ⑩)
/// 이 기기의 모든 암호화 키·관리 토큰·레지스트리를 JSON 파일로 생성.
/// 웹(src/lib/key-backup.ts)과 동일 포맷 — 복구는 Phase 2 기기키에서 제공.
class KeyBackupResult {
  const KeyBackupResult({required this.file, required this.itemCount});

  final File file;
  final int itemCount;
}

Future<KeyBackupResult> exportKeyBackup() async {
  final prefs = await SharedPreferences.getInstance();
  final imageKeys = <String, String>{};
  final responseKeys = <String, dynamic>{};
  final respondentKeys = <String, String>{};
  final adminTokens = <String, String>{};
  List<dynamic> registry = const [];

  for (final k in prefs.getKeys()) {
    if (k.startsWith('wslrun_imgkey_')) {
      final v = prefs.getString(k);
      if (v != null) imageKeys[k.substring('wslrun_imgkey_'.length)] = v;
    } else if (k.startsWith('wslrun_respkey_')) {
      final v = prefs.getString(k);
      if (v != null) {
        final ref = k.substring('wslrun_respkey_'.length);
        try {
          responseKeys[ref] = jsonDecode(v);
        } catch (_) {
          responseKeys[ref] = v;
        }
      }
    } else if (k.startsWith('wslrun_respondent_')) {
      final v = prefs.getString(k);
      if (v != null) {
        respondentKeys[k.substring('wslrun_respondent_'.length)] = v;
      }
    } else if (k.startsWith('wslrun_admin_app:')) {
      final v = prefs.getString(k);
      if (v != null) adminTokens[k.substring('wslrun_admin_app:'.length)] = v;
    } else if (k == 'invite_registry') {
      final v = prefs.getString(k);
      if (v != null) {
        try {
          final parsed = jsonDecode(v);
          if (parsed is List) registry = parsed;
        } catch (_) {}
      }
    }
  }

  final backup = {
    'format': 'ansim-key-backup',
    'version': 1,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'imageKeys': imageKeys,
    'responseKeys': responseKeys,
    'respondentKeys': respondentKeys,
    'adminTokens': adminTokens,
    'masterKey': null,
    'registry': registry,
  };

  final count = imageKeys.length +
      responseKeys.length +
      adminTokens.length +
      registry.length;
  final dir = await Directory.systemTemp.createTemp('ansim_keys_');
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp =
      '${now.year}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}${two(now.second)}';
  final file = File('${dir.path}/ansim-keys-$stamp.json');
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(backup));
  return KeyBackupResult(file: file, itemCount: count);
}
