import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wslrun_app/resp_crypto.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ECDH P-256 + AES-GCM 응답 암호화/복호화 라운드트립', () async {
    SharedPreferences.setMockInitialValues({});

    final organizer = await generateResponseKeyPair();
    // 공개키는 65B uncompressed point (0x04||x||y) → b64url 디코딩 시 65B
    final pubBytes = base64Url.decode(
      organizer.publicB64.padRight(
        organizer.publicB64.length +
            (4 - organizer.publicB64.length % 4) % 4,
        '=',
      ),
    );
    expect(pubBytes.length, 65);
    expect(pubBytes[0], 0x04);

    // 참여자 측 암호화 — 임시 키쌍은 함수 내부에서 생성
    final blob = await encryptResponse(organizer.publicB64, {
      'a': '테스트별명',
      's': 'attend',
    });
    expect(blob.isNotEmpty, isTrue);
    // 서버 관점: blob은 평문이 아님
    expect(blob.contains('테스트별명'), isFalse);

    // 초대자 측 복호화
    final decrypted = await decryptResponse(organizer.d, blob);
    expect(decrypted, isNotNull);
    expect(decrypted!['a'], '테스트별명');
    expect(decrypted['s'], 'attend');
  });

  test('잘못된 개인키로는 복호화 실패 (null)', () async {
    SharedPreferences.setMockInitialValues({});
    final organizer = await generateResponseKeyPair();
    final other = await generateResponseKeyPair();
    final blob = await encryptResponse(organizer.publicB64, {
      'a': 'x',
      's': 'maybe',
    });
    expect(await decryptResponse(other.d, blob), isNull);
  });

  test('키/응답자 키 로컬 저장', () async {
    SharedPreferences.setMockInitialValues({});
    final pair = await generateResponseKeyPair();
    await saveResponseKey('inv-1', pair);
    final loaded = await loadResponseKey('inv-1');
    expect(loaded, isNotNull);
    expect(loaded!.length, 32);

    final k1 = await getOrCreateRespondentKey('inv-1');
    final k2 = await getOrCreateRespondentKey('inv-1');
    expect(k1, k2); // 같은 기기/초대장이면 동일 키 (upsert dedup)
    final k3 = await getOrCreateRespondentKey('inv-2');
    expect(k3, isNot(k1));
  });
}
