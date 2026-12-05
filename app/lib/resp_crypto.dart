import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/ecc_base.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 응답 데이터 E2EE — 웹(resp-crypto.ts, WebCrypto)과 동일 규격
/// ECDH P-256(비대칭) + AES-256-GCM. pointycastle로 ECDH 수행
/// (cryptography 패키지의 DartEcdh는 미구현 — Flutter 네이티브 플러그인 없음).
///
/// blob = ephPubRaw(65B, 0x04||x||y) || nonce(12B) || ciphertext || mac(16B)
/// shared = ECDH(eph, organizer) x좌표 32B → SHA-256 → AES-256-GCM 키
///
/// 초대자 개인키(d)는 생성자 기기 SharedPreferences에만 저장.
final _ecParams = ECDomainParameters('prime256v1') as ECDomainParametersImpl;
final _aes = AesGcm.with256bits();
final _sha256 = Sha256();
const _pubLen = 65;
const _nonceLen = 12;
const _keyPrefix = 'wslrun_respkey_';
const _respondentPrefix = 'wslrun_respondent_';

String respKeyStorageKey(String ref) => '$_keyPrefix$ref';
String respondentKeyStorageKey(String ref) => '$_respondentPrefix$ref';

/// 개인키 저장 형식: {'d': base64url(32B), 'pub': base64url(65B)}
class ResponseKeyPair {
  const ResponseKeyPair({required this.d, required this.publicB64});

  /// 개인키 스칼라 d — 32B big-endian
  final Uint8List d;

  /// 공개키 — 65B uncompressed point, base64url
  final String publicB64;
}

String _b64urlNoPad(Uint8List bytes) =>
    base64UrlEncode(bytes).replaceAll('=', '');

Uint8List _b64urlToBytes(String s) {
  final padded =
      s.padRight(s.length + (4 - s.length % 4) % 4, '=');
  return Uint8List.fromList(base64Url.decode(padded));
}

/// 32B 난수 → [1, n-1] 스칼라 d + 공개점 Q=d·G
Future<ResponseKeyPair> generateResponseKeyPair() async {
  final rng = Random.secure();
  final seed = Uint8List(32);
  for (var i = 0; i < seed.length; i++) {
    seed[i] = rng.nextInt(256);
  }
  return _keyPairFromScalar(_bytesToBigInt(seed));
}

ResponseKeyPair _keyPairFromScalar(BigInt raw) {
  final n = _ecParams.n;
  var d = raw % n;
  if (d <= BigInt.zero) d = BigInt.one;
  final dBytes = _bigIntToBytes(d, 32);
  final q = _ecParams.G * d;
  if (q == null) throw StateError('scalar multiplication failed');
  final pub = Uint8List.fromList(q.getEncoded(false)); // 0x04||x||y (65B)
  return ResponseKeyPair(d: dBytes, publicB64: _b64urlNoPad(pub));
}

BigInt _bytesToBigInt(Uint8List bytes) {
  var v = BigInt.zero;
  for (final b in bytes) {
    v = (v << 8) | BigInt.from(b);
  }
  return v;
}

Uint8List _bigIntToBytes(BigInt v, int len) {
  final out = Uint8List(len);
  var x = v;
  for (var i = len - 1; i >= 0; i--) {
    out[i] = (x & BigInt.from(0xff)).toInt();
    x >>= 8;
  }
  return out;
}

/// ECDH 공유 비밀 — x좌표 32B (WebCrypto deriveBits와 동일 규격)
Uint8List _ecdhShared(Uint8List myD, Uint8List remotePub65) {
  final params = _ecParams;
  final remoteQ = params.curve.decodePoint(remotePub65);
  if (remoteQ == null || remoteQ.isInfinity) {
    throw StateError('invalid remote public key');
  }
  final priv = ECPrivateKey(_bytesToBigInt(myD), params);
  final pub = ECPublicKey(remoteQ, params);
  final agreement = ECDHBasicAgreement()..init(priv);
  final x = agreement.calculateAgreement(pub);
  return _bigIntToBytes(x, 32);
}

Future<Uint8List> _aesKey(Uint8List shared32) async {
  final digest = await _sha256.hash(shared32);
  return Uint8List.fromList(digest.bytes);
}

/// {별명, status} → ECIES 암호문 (base64url)
Future<String> encryptResponse(
  String organizerPubB64,
  Map<String, String> payload,
) async {
  final eph = await generateResponseKeyPair();
  final shared = _ecdhShared(
    eph.d,
    _b64urlToBytes(organizerPubB64),
  );
  final aesKey = await _aesKey(shared);
  final plain = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
  final box = await _aes.encrypt(plain, secretKey: SecretKey(aesKey));

  final ephPub = _b64urlToBytes(eph.publicB64);
  final blob = Uint8List(
    _pubLen + _nonceLen + box.cipherText.length + box.mac.bytes.length,
  );
  var off = 0;
  blob.setRange(off, off + _pubLen, ephPub);
  off += _pubLen;
  blob.setRange(off, off + _nonceLen, box.nonce);
  off += _nonceLen;
  blob.setRange(off, off + box.cipherText.length, box.cipherText);
  off += box.cipherText.length;
  blob.setRange(off, off + box.mac.bytes.length, box.mac.bytes);
  return _b64urlNoPad(blob);
}

/// 암호문 → {a: 별명, s: status} — 복호화 실패 시 null
Future<Map<String, String>?> decryptResponse(
  Uint8List myD,
  String blobB64,
) async {
  try {
    final blob = _b64urlToBytes(blobB64);
    if (blob.length < _pubLen + _nonceLen + 16) return null;
    final ephPub = blob.sublist(0, _pubLen);
    final nonce = blob.sublist(_pubLen, _pubLen + _nonceLen);
    final ct = blob.sublist(_pubLen + _nonceLen);
    final mac = ct.sublist(ct.length - 16);
    final cipherText = ct.sublist(0, ct.length - 16);

    final shared = _ecdhShared(myD, Uint8List.fromList(ephPub));
    final aesKey = await _aesKey(shared);
    final plain = await _aes.decrypt(
      SecretBox(
        cipherText,
        nonce: nonce,
        mac: Mac(mac),
      ),
      secretKey: SecretKey(aesKey),
    );
    final parsed = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    final a = parsed['a'];
    final s = parsed['s'];
    if (a is! String || s is! String) return null;
    final out = <String, String>{'a': a, 's': s};
    final m = parsed['m'];
    if (m is String && m.isNotEmpty) out['m'] = m;
    return out;
  } catch (_) {
    return null;
  }
}

// ---------- 키 로컬 저장 (생성자 기기 전용) ----------
Future<void> saveResponseKey(String ref, ResponseKeyPair pair) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    respKeyStorageKey(ref),
    jsonEncode({'d': _b64urlNoPad(pair.d), 'pub': pair.publicB64}),
  );
}

/// 개인키 스칼라 d (32B) — 복호화용. 공개키는 invitation.response_pubkey가 정본.
Future<Uint8List?> loadResponseKey(String ref) async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(respKeyStorageKey(ref));
  if (raw == null) return null;
  try {
    final d = _b64urlToBytes(
      (jsonDecode(raw) as Map<String, dynamic>)['d'] as String,
    );
    return d.length == 32 ? d : null;
  } catch (_) {
    return null;
  }
}

/// 응답자 dedup 키 — 기기 로컬 랜덤 (개인정보 아님, 재응답 시 같은 행 upsert)
Future<String> getOrCreateRespondentKey(String ref) async {
  final prefs = await SharedPreferences.getInstance();
  final key = respondentKeyStorageKey(ref);
  var v = prefs.getString(key);
  if (v == null) {
    final rng = Random.secure();
    final bytes = Uint8List(16);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rng.nextInt(256);
    }
    v = _b64urlNoPad(bytes);
    await prefs.setString(key, v);
  }
  return v;
}
