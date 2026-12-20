import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/sync/sync_crypto.dart';
import 'package:paper_space/features/sync/sync_models.dart';

void main() {
  const passphrase = 'correct horse battery staple';
  const testKdf = SyncKdfParams.argon2id(
    memoryKiB: 1024,
    iterations: 1,
    parallelism: 1,
  );
  final payload = utf8.encode('{"notes":[]}');

  Future<SyncEnvelope> seal({
    String phrase = passphrase,
    List<int>? body,
    SyncKdfParams kdf = testKdf,
    String scope = syncScopeFull,
  }) {
    return sealSyncPayload(
      passphrase: phrase,
      payload: body ?? payload,
      deviceId: 'dev-1',
      deviceName: '手机',
      exportedAt: DateTime.utc(2026, 12, 12, 9),
      rowCounts: const {'notes': 0},
      schemaVersion: 3,
      scope: scope,
      kdf: kdf,
    );
  }

  test(
    '默认新包使用 Argon2id 64 MiB / 3 次 / 4 并行并可解封',
    () async {
      final envelope = await seal(kdf: const SyncKdfParams.argon2id());
      expect(envelope.kdfAlgorithm, syncKdfArgon2id);
      expect(envelope.version, argon2EnvelopeVersion);
      expect(envelope.memoryKiB, syncArgon2MemoryKiB);
      expect(envelope.iterations, syncArgon2Iterations);
      expect(envelope.parallelism, syncArgon2Parallelism);
      expect(envelope.payload, isNot(contains('notes')));
      final restored = decodeSyncEnvelope(encodeSyncEnvelope(envelope));
      expect(restored.kdfAlgorithm, syncKdfArgon2id);
      expect(restored.memoryKiB, 65536);
      expect(restored.iterations, 3);
      expect(restored.parallelism, 4);
      expect(
        await openSyncPayload(passphrase: passphrase, envelope: restored),
        payload,
      );
    },
    // CI 并发跑全量测试时 64 MiB Argon2id 可能超过默认 30 秒；这是生产参数用例，
    // 不降低 KDF 强度，只给足执行时间。
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('新包 JSON 写入 Argon2id 参数，进度/刷题 scope 同样用版本 3', () async {
    final envelope = await seal();
    final json =
        jsonDecode(encodeSyncEnvelope(envelope)) as Map<String, dynamic>;
    final kdf = json['kdf'] as Map<String, dynamic>;
    expect(kdf['alg'], syncKdfArgon2id);
    expect(kdf['memory_kib'], 1024);
    expect(kdf['iterations'], 1);
    expect(kdf['parallelism'], 1);
    final progress = await seal(scope: syncScopeProgress);
    final practice = await seal(scope: syncScopePractice);
    expect(progress.version, argon2EnvelopeVersion);
    expect(practice.version, argon2EnvelopeVersion);
  });

  test('旧 PBKDF2-HMAC-SHA256 包仍可读取', () async {
    final envelope = await seal(
      kdf: const SyncKdfParams.pbkdf2(iterations: 1000),
    );
    expect(envelope.kdfAlgorithm, syncKdf);
    expect(envelope.version, syncFormatVersion);
    final restored = decodeSyncEnvelope(encodeSyncEnvelope(envelope));
    expect(restored.kdfAlgorithm, syncKdf);
    expect(restored.iterations, 1000);
    expect(
      await openSyncPayload(passphrase: passphrase, envelope: restored),
      payload,
    );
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
      kdfAlgorithm: envelope.kdfAlgorithm,
      iterations: envelope.iterations,
      memoryKiB: envelope.memoryKiB,
      parallelism: envelope.parallelism,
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

  test('信封 JSON 往返保留头信息与 KDF 参数', () async {
    final envelope = await seal();
    final restored = decodeSyncEnvelope(encodeSyncEnvelope(envelope));
    expect(restored.deviceId, 'dev-1');
    expect(restored.deviceName, '手机');
    expect(restored.schemaVersion, 3);
    expect(restored.rowCounts['notes'], 0);
    expect(restored.exportedAt.toUtc(), envelope.exportedAt.toUtc());
    expect(restored.kdfAlgorithm, envelope.kdfAlgorithm);
    expect(restored.memoryKiB, envelope.memoryKiB);
    expect(restored.parallelism, envelope.parallelism);
    expect(
      await openSyncPayload(passphrase: passphrase, envelope: restored),
      payload,
    );
  });

  test('格式、版本、KDF 与参数不合规时拒绝', () {
    expect(
      () => SyncEnvelope.parse(const {'format': 'other'}),
      throwsA(isA<SyncFormatException>()),
    );
    Map<String, dynamic> base() => {
      'format': syncFormat,
      'version': argon2EnvelopeVersion,
      'scope': syncScopeFull,
      'device_id': 'x',
      'device_name': 'y',
      'exported_at': 1,
      'schema_version': 1,
      'rows': const <String, int>{},
      'kdf': {
        'alg': syncKdfArgon2id,
        'memory_kib': 65536,
        'iterations': 3,
        'parallelism': 4,
        'salt': 'AAAA',
      },
      'cipher': const {'alg': syncCipher, 'nonce': 'a', 'mac': 'a'},
      'payload': 'a',
    };
    expect(
      () => SyncEnvelope.parse(base()..['version'] = 99),
      throwsA(isA<SyncFormatException>()),
    );
    expect(
      () => SyncEnvelope.parse(
        base()..['kdf'] = {'alg': 'unknown', 'iterations': 1, 'salt': 'a'},
      ),
      throwsA(isA<SyncFormatException>()),
    );
    expect(
      () => SyncEnvelope.parse(
        base()
          ..['kdf'] = {
            'alg': syncKdfArgon2id,
            'memory_kib': 1,
            'iterations': 3,
            'parallelism': 4,
            'salt': 'a',
          },
      ),
      throwsA(isA<SyncFormatException>()),
    );
    expect(
      () => decodeSyncEnvelope('not json'),
      throwsA(isA<SyncFormatException>()),
    );
  });

  test('KDF 参数只接受当前生产范围，拒绝远端放大', () {
    Map<String, dynamic> base(Map<String, dynamic> kdf) => {
      'format': syncFormat,
      'version': argon2EnvelopeVersion,
      'scope': syncScopeFull,
      'device_id': 'x',
      'device_name': 'y',
      'exported_at': 1,
      'schema_version': 1,
      'rows': const <String, int>{},
      'kdf': kdf,
      'cipher': const {'alg': syncCipher, 'nonce': 'a', 'mac': 'a'},
      'payload': 'a',
    };

    Map<String, dynamic> argon({int? memory, int? iterations, int? theP}) => {
      'alg': syncKdfArgon2id,
      'memory_kib': memory ?? syncArgon2MemoryKiB,
      'iterations': iterations ?? syncArgon2Iterations,
      'parallelism': theP ?? syncArgon2Parallelism,
      'salt': 'AAAA',
    };

    expect(SyncEnvelope.parse(base(argon())).memoryKiB, syncArgon2MemoryKiB);
    for (final kdf in [
      argon(memory: syncArgon2MemoryKiB + 1),
      argon(iterations: syncArgon2Iterations + 1),
      argon(theP: syncArgon2Parallelism + 1),
      {
        'alg': syncKdfPbkdf2,
        'iterations': syncPbkdf2MaxIterations + 1,
        'salt': 'AAAA',
      },
    ]) {
      expect(
        () => SyncEnvelope.parse(base(kdf)),
        throwsA(isA<SyncFormatException>()),
      );
    }
    expect(
      SyncEnvelope.parse(
        base({
          'alg': syncKdfPbkdf2,
          'iterations': syncPbkdf2Iterations,
          'salt': 'AAAA',
        }),
      ).iterations,
      syncPbkdf2Iterations,
    );
  });
}
