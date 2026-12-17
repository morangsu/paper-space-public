import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'sync_models.dart';

/// PBKDF2 迭代次数：手机上约 0.2–0.4s，足以让离线爆破变贵。
const int syncKdfIterations = 210000;

const int _saltBytes = 16;
const int _nonceBytes = 12;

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
  int iterations = syncKdfIterations,
  Map<String, int> seen = const {},
}) async {
  if (passphrase.isEmpty) {
    throw ArgumentError('passphrase must not be empty');
  }
  final salt = _randomBytes(_saltBytes);
  final nonce = _randomBytes(_nonceBytes);
  final key = await _deriveKey(passphrase, salt, iterations);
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
    version: scope == syncScopeProgress || scope == syncScopePractice
        ? progressEnvelopeVersion
        : syncFormatVersion,
    scope: scope,
    iterations: iterations,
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
  final key = await _deriveKey(passphrase, salt, envelope.iterations);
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
  int iterations,
) {
  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  return pbkdf2.deriveKey(
    secretKey: SecretKey(utf8.encode(passphrase)),
    nonce: salt,
  );
}

Uint8List _decodeBase64(String value, String field) {
  try {
    return base64Decode(value);
  } on FormatException {
    throw SyncFormatException('同步包字段 $field 不是合法 base64');
  }
}
