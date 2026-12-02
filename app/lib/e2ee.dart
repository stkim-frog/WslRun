import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 장소 사진 E2EE — 웹(WebCrypto)과 동일 규격
/// 포맷: nonce(12B) || ciphertext || tag(16B), AES-256-GCM
/// 키는 base64url 문자열 — URL fragment(#k=) 또는 로컬 저장소에만 존재
final _algo = AesGcm.with256bits();
const _encBucket = 'place-images-enc';
const _publicBucket = 'place-images';
const _imgKeyPrefix = 'wslrun_imgkey_';

String get encBucket => _encBucket;
String get publicBucket => _publicBucket;
String imgKeyStorageKey(String ref) => '$_imgKeyPrefix$ref';

/// 32바이트 랜덤 키 생성 → base64url (패딩 없음, URL fragment 안전)
Future<String> generateImageKey() async {
  final rng = Random.secure();
  final bytes = Uint8List(32);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = rng.nextInt(256);
  }
  return base64UrlEncode(bytes).replaceAll('=', '');
}

Future<SecretKey> _secretKey(String keyB64) async {
  final padded = keyB64.padRight(keyB64.length + (4 - keyB64.length % 4) % 4, '=');
  final bytes = base64Url.decode(padded);
  return SecretKey(bytes);
}

/// 평문 → nonce||ct||tag 암호문
Future<Uint8List> encryptBytes(Uint8List plain, String keyB64) async {
  final box = await _algo.encrypt(
    plain,
    secretKey: await _secretKey(keyB64),
  );
  return box.concatenation();
}

/// 암호문 → 평문 (복호화 실패 시 예외)
Future<Uint8List> decryptBytes(Uint8List enc, String keyB64) async {
  final nonce = enc.sublist(0, 12);
  final mac = enc.sublist(enc.length - 16);
  final cipherText = enc.sublist(12, enc.length - 16);
  final plain = await _algo.decrypt(
    SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(mac),
    ),
    secretKey: await _secretKey(keyB64),
  );
  return Uint8List.fromList(plain);
}

// ---------- 키 로컬 저장 (생성자 기기 전용) ----------
Future<void> saveImageKey(String ref, String keyB64) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(imgKeyStorageKey(ref), keyB64);
}

Future<String?> loadImageKey(String ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(imgKeyStorageKey(ref));
}
