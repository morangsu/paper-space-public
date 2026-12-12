import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/sync/sync_crypto.dart';
import 'package:paper_space/features/sync/sync_models.dart';

void main() {
  const passphrase = 'correct horse battery staple';
  final payload = utf8.encode('{"notes":[]}');

  Future<SyncEnvelope> seal({String phrase = passphrase, List<int>? body, int iterations = 1000}) {
    return sealSyncPayload(
      passphrase: phrase,
      payload: body ?? payload,
      deviceId: 'dev-1',
      deviceName: '手机',
      exportedAt: DateTime.utc(2026, 12, 12, 9),
      rowCounts: const {'notes': 0},
      schemaVersion: 3,
      iterations: iterations,
    );
  }

  test('口令封装 → 解封得到原字节', () async {
    final envelope = await seal();
    final clear = await openSyncPayload(passphrase: passphrase, envelope: envelope);
    expect(clear, payload);
    expect(envelope.payload, isNot(contains('notes')));
  });

  test('口令错 → SyncPassphraseException', () async {
    final envelope = await seal();
    await expectLater(
      openSyncPayload(passphrase: 'wrong passphrase', envelope: envelope),
      throwsA(isA<SyncPassphraseException>()),
    );
  });

  test('密文被改动 → 认证失败', () async {
    final envelope = await seal();
    final tampered = SyncEnvelope(
      deviceId: envelope.deviceId,
      deviceName: envelope.deviceName,
      exportedAt: envelope.exportedAt,
      rowCounts: envelope.rowCounts,
      schemaVersion: envelope.schemaVersion,
      iterations: envelope.iterations,
      salt: envelope.salt,
      nonce: envelope.nonce,
      mac: envelope.mac,
      payload: base64Encode(base64Decode(envelope.payload).reversed.toList()),
    );
    await expectLater(
      openSyncPayload(passphrase: passphrase, envelope: tampered),
      throwsA(isA<SyncPassphraseException>()),
    );
  });

  test('信封 JSON 往返保留头信息', () async {
    final envelope = await seal();
    final restored = decodeSyncEnvelope(encodeSyncEnvelope(envelope));
    expect(restored.deviceId, 'dev-1');
    expect(restored.deviceName, '手机');
    expect(restored.schemaVersion, 3);
    expect(restored.rowCounts['notes'], 0);
    expect(restored.exportedAt.toUtc(), envelope.exportedAt.toUtc());
    expect(await openSyncPayload(passphrase: passphrase, envelope: restored), payload);
  });

  test('格式与版本不合规时拒绝', () {
    expect(
      () => SyncEnvelope.parse(const {'format': 'other'}),
      throwsA(isA<SyncFormatException>()),
    );
    expect(
      () => SyncEnvelope.parse({
        'format': syncFormat,
        'version': 99,
        'device_id': 'x',
        'device_name': 'y',
        'exported_at': 1,
        'schema_version': 1,
        'rows': const <String, int>{},
        'kdf': const {'alg': syncKdf, 'iterations': 1, 'salt': 'a'},
        'cipher': const {'alg': syncCipher, 'nonce': 'a', 'mac': 'a'},
        'payload': 'a',
      }),
      throwsA(isA<SyncFormatException>()),
    );
    expect(
      () => decodeSyncEnvelope('not json'),
      throwsA(isA<SyncFormatException>()),
    );
  });
}
