import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

import '../sync/sync_crypto.dart';
import '../sync/sync_models.dart';

/// 题目图片超过该字节数才拆成独立资产；小图继续内嵌在题目 JSON 中。
const int practiceAssetOffloadThreshold = 48 * 1024;

const String practiceAssetRefPrefix = 'asset://';
const String practiceAssetBlobMagic = 'PSA1';

class PracticeImageData {
  const PracticeImageData({required this.mime, required this.bytes});

  final String mime;
  final Uint8List bytes;
}

/// 解析 `data:image/...;base64,...` 或纯 base64 图片；失败返回 null（保持原样内嵌）。
PracticeImageData? parsePracticeImage(String raw) {
  final text = raw.trim();
  if (text.isEmpty || text.startsWith(practiceAssetRefPrefix)) return null;
  String? mime;
  var payload = text;
  if (text.startsWith('data:')) {
    final comma = text.indexOf(',');
    if (comma < 0) return null;
    final header = text.substring(5, comma);
    if (!header.toLowerCase().contains('base64')) return null;
    final slash = header.indexOf('/');
    final semi = header.indexOf(';');
    if (slash > 0) {
      final candidate = header.substring(0, semi < 0 ? header.length : semi);
      final lower = candidate.toLowerCase();
      if (RegExp(r'^image/[a-z0-9.+-]+$').hasMatch(lower)) mime = lower;
    }
    payload = text.substring(comma + 1);
  }
  payload = payload.replaceAll(RegExp(r'\s+'), '');
  if (payload.isEmpty) return null;
  try {
    final bytes = base64Decode(payload);
    if (bytes.isEmpty) return null;
    return PracticeImageData(
      mime: mime ?? _sniffImageMime(bytes),
      bytes: bytes,
    );
  } on FormatException {
    return null;
  }
}

String _sniffImageMime(Uint8List bytes) {
  bool startsWith(List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (startsWith(const [0x47, 0x49, 0x46, 0x38])) return 'image/gif';
  if (bytes.length >= 12 &&
      startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return 'image/png';
}

/// 资产明文 blob：魔数 + 1 字节 MIME 长度 + MIME + 图片原始字节。
///
/// 资产文件名/引用用 blob 的 SHA-256（包含 MIME），避免同一字节以不同 MIME
/// 复用同一资产时丢类型；接收端按 blob 摘要校验完整性。
Uint8List encodePracticeAssetBlob(PracticeImageData image) {
  final mimeBytes = utf8.encode(image.mime);
  if (mimeBytes.length > 255) {
    throw const FormatException('图片 MIME 类型过长');
  }
  final out = BytesBuilder(copy: false)
    ..add(ascii.encode(practiceAssetBlobMagic))
    ..addByte(mimeBytes.length)
    ..add(mimeBytes)
    ..add(image.bytes);
  return out.toBytes();
}

PracticeImageData decodePracticeAssetBlob(Uint8List blob) {
  if (blob.length < 5 ||
      String.fromCharCodes(blob.sublist(0, 4)) != practiceAssetBlobMagic) {
    throw const SyncFormatException('图片资产内容损坏');
  }
  final mimeLen = blob[4];
  final mimeStart = 5;
  final bytesStart = mimeStart + mimeLen;
  if (mimeLen == 0 || bytesStart > blob.length) {
    throw const SyncFormatException('图片资产 MIME 信息损坏');
  }
  final mime = utf8.decode(blob.sublist(mimeStart, bytesStart));
  if (!RegExp(r'^image/[a-z0-9.+-]+$').hasMatch(mime)) {
    throw const SyncFormatException('图片资产 MIME 类型不合法');
  }
  return PracticeImageData(
    mime: mime,
    bytes: Uint8List.sublistView(blob, bytesStart),
  );
}

String practiceAssetSha(Uint8List blob) =>
    crypto.sha256.convert(blob).toString();

String practiceAssetNameFromSha(String sha) => 'practice_asset.$sha.b64';

String practiceAssetRefFromSha(String sha) => '$practiceAssetRefPrefix$sha';

String? practiceAssetShaFromRef(String value) {
  if (!value.startsWith(practiceAssetRefPrefix)) return null;
  final sha = value.substring(practiceAssetRefPrefix.length);
  return RegExp(r'^[0-9a-f]{64}$').hasMatch(sha) ? sha : null;
}

String practiceDataUrl(PracticeImageData image) =>
    'data:${image.mime};base64,${base64Encode(image.bytes)}';

/// 刷题图片资产加密：一个同步会话共用一个随机 salt/KDF 密钥，
/// 每张图独立随机 nonce；其他设备收到时按 salt 缓存派生密钥，
/// 避免每张图都跑一次 PBKDF2。
class PracticeAssetCipher {
  PracticeAssetCipher(this.passphrase, {this.iterations = syncKdfIterations});

  final String passphrase;
  final int iterations;
  Uint8List? _encryptSalt;
  SecretKey? _encryptKey;
  final Map<String, SecretKey> _decryptKeys = {};

  Future<SecretKey> _derive(Uint8List salt, int iter) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iter,
      bits: 256,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  Uint8List _randomBytes(int length) {
    final random = Random.secure();
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = random.nextInt(256);
    }
    return bytes;
  }

  Future<String> encrypt(Uint8List plaintext) async {
    final salt = _encryptSalt ??= _randomBytes(16);
    final key = _encryptKey ??= await _derive(salt, iterations);
    final nonce = _randomBytes(12);
    final box = await AesGcm.with256bits().encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
    );
    return jsonEncode(<String, dynamic>{
      'v': 1,
      'kdf': 'pbkdf2-hmac-sha256',
      'iterations': iterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'mac': base64Encode(box.mac.bytes),
      'cipher': base64Encode(box.cipherText),
    });
  }

  Future<Uint8List> decrypt(String text) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const SyncFormatException('图片资产不是合法 JSON');
    }
    if (decoded is! Map) {
      throw const SyncFormatException('图片资产格式不对');
    }
    if (decoded['v'] != 1 || decoded['kdf'] != 'pbkdf2-hmac-sha256') {
      throw const SyncFormatException('图片资产来自不支持的版本');
    }
    final iter = (decoded['iterations'] as num?)?.toInt() ?? syncKdfIterations;
    final Uint8List salt;
    final Uint8List nonce;
    final Uint8List mac;
    final Uint8List cipher;
    try {
      salt = base64Decode('${decoded['salt']}');
      nonce = base64Decode('${decoded['nonce']}');
      mac = base64Decode('${decoded['mac']}');
      cipher = base64Decode('${decoded['cipher']}');
    } on FormatException {
      throw const SyncFormatException('图片资产加密字段不是合法 base64');
    }
    final cacheKey = '${base64Encode(salt)}|$iter';
    final key = _decryptKeys[cacheKey] ??= await _derive(salt, iter);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipher, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const SyncFormatException('图片资产解不开（口令不一致或文件损坏）');
    }
  }
}
