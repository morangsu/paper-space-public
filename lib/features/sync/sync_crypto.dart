import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'sync_models.dart';

/// 旧 PBKDF2 包兼容用的默认迭代次数。
const int syncKdfIterations = syncPbkdf2Iterations;

const int _saltBytes = 16;
const int _nonceBytes = 12;

SyncKdfParams _defaultSyncKdf = const SyncKdfParams.argon2id();

/// 仅测试使用：把未显式指定 [kdf] 的封装切到低成本参数，避免并发测试
/// 同时跑多份 64 MiB Argon2id 导致超时。生产代码不要调用。
void debugSetDefaultSyncKdf(SyncKdfParams value) {
  _defaultSyncKdf = value;
}

final Random _random = Random.secure();

Uint8List _randomBytes(int length) {
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = _random.nextInt(256);
  }
  return bytes;
}

/// 用口令把备份载荷封成同步包。
///
/// 载荷就是现有 v2 备份 JSON 的 UTF-8 字节：加密只加一层壳，恢复/合并逻辑完全复用。
Future<SyncEnvelope> sealSyncPayload({
  required String passphrase,
  required List<int> payload,
  required String deviceId,
  required String deviceName,
  required DateTime exportedAt,
  required Map<String, int> rowCounts,
  required int schemaVersion,
  String scope = syncScopeFull,
  SyncKdfParams? kdf,
  Map<String, int> seen = const {},
}) async {
  if (passphrase.isEmpty) {
    throw ArgumentError('passphrase must not be empty');
  }
  final effectiveKdf = kdf ?? _defaultSyncKdf;
  _validateKdf(effectiveKdf);
  final salt = _randomBytes(_saltBytes);
  final nonce = _randomBytes(_nonceBytes);
  final key = await _deriveKey(passphrase, salt, effectiveKdf);
  final box = await AesGcm.with256bits().encrypt(
    payload,
    secretKey: key,
    nonce: nonce,
  );
  return SyncEnvelope(
    deviceId: deviceId,
    deviceName: deviceName,
    exportedAt: exportedAt.toUtc(),
    rowCounts: rowCounts,
    schemaVersion: schemaVersion,
    version: effectiveKdf.isArgon2id
        ? argon2EnvelopeVersion
        : (scope == syncScopeProgress || scope == syncScopePractice
            ? progressEnvelopeVersion
            : syncFormatVersion),
    scope: scope,
    kdfAlgorithm: effectiveKdf.algorithm,
    iterations: effectiveKdf.iterations,
    memoryKiB: effectiveKdf.memoryKiB,
    parallelism: effectiveKdf.parallelism,
    salt: base64Encode(salt),
    nonce: base64Encode(nonce),
    mac: base64Encode(box.mac.bytes),
    payload: base64Encode(box.cipherText),
    seen: seen,
  );
}

/// 用口令解开同步包；口令错或密文被改动都会抛 [SyncPassphraseException]。
Future<Uint8List> openSyncPayload({
  required String passphrase,
  required SyncEnvelope envelope,
}) async {
  final salt = _decodeBase64(envelope.salt, 'salt');
  final nonce = _decodeBase64(envelope.nonce, 'nonce');
  final mac = _decodeBase64(envelope.mac, 'mac');
  final cipherText = _decodeBase64(envelope.payload, 'payload');
  final key = await _deriveKey(passphrase, salt, envelope.kdfParams);
  try {
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
    );
    return Uint8List.fromList(clear);
  } on SecretBoxAuthenticationError {
    throw const SyncPassphraseException();
  }
}

Future<SecretKey> _deriveKey(
  String passphrase,
  Uint8List salt,
  SyncKdfParams kdf,
) async {
  final secretKey = SecretKey(utf8.encode(passphrase));
  if (kdf.algorithm == syncKdfPbkdf2) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: kdf.iterations,
      bits: 256,
    );
    return pbkdf2.deriveKey(secretKey: secretKey, nonce: salt);
  }
  if (kdf.algorithm == syncKdfArgon2id) {
    final memory = kdf.memoryKiB;
    final parallelism = kdf.parallelism;
    if (memory == null || parallelism == null) {
      throw const SyncFormatException('同步包缺少 Argon2id 参数');
    }
    final argon2id = Argon2id(
      memory: memory,
      iterations: kdf.iterations,
      parallelism: parallelism,
      hashLength: 32,
    );
    return argon2id.deriveKey(secretKey: secretKey, nonce: salt);
  }
  throw const SyncFormatException('同步包使用了不支持的密钥派生算法');
}

void _validateKdf(SyncKdfParams kdf) {
  if (kdf.algorithm == syncKdfArgon2id) {
    final memory = kdf.memoryKiB;
    final parallelism = kdf.parallelism;
    if (memory == null ||
        parallelism == null ||
        parallelism < 1 ||
        parallelism > syncArgon2MaxParallelism ||
        memory < 8 * parallelism ||
        memory > syncArgon2MaxMemoryKiB ||
        kdf.iterations < 1 ||
        kdf.iterations > syncArgon2MaxIterations) {
      throw ArgumentError('invalid Argon2id parameters');
    }
    return;
  }
  if (kdf.algorithm != syncKdfPbkdf2 ||
      kdf.iterations < 1 ||
      kdf.iterations > syncPbkdf2MaxIterations) {
    throw ArgumentError('invalid PBKDF2 parameters');
  }
}

Uint8List _decodeBase64(String value, String field) {
  try {
    return base64Decode(value);
  } on FormatException {
    throw SyncFormatException('同步包字段 $field 不是合法 base64');
  }
}
