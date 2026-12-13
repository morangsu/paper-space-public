import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 云端 AI 配置（明文部分，密钥不在这里）。
///
/// 密钥单独走 [AiSecretStore]：AES-256-GCM 加密后存 flutter_secure_storage
/// （Android 上就是 Keystore 保护的存储），**永不进数据库、永不进备份**。
class AiCloudConfig {
  const AiCloudConfig({
    this.enabled = false,
    this.provider = '',
    this.model = '',
    this.baseUrl = '',
    this.hasApiKey = false,
  });

  /// 云端 AI 总开关，默认关（契约 §3.8）。
  final bool enabled;

  /// 服务商标识（openai / deepseek / custom …）。
  final String provider;

  /// 模型名（契约 §7.16：必须有独立输入框，自定义服务商时必填）。
  final String model;

  /// Base URL（自定义服务商时用）。
  final String baseUrl;

  /// 是否有已保存的密钥（只暴露布尔，不回传明文）。
  final bool hasApiKey;

  /// 配置是否足够发起请求。
  bool get isReady =>
      enabled && baseUrl.trim().isNotEmpty && model.trim().isNotEmpty && hasApiKey;

  AiCloudConfig copyWith({
    bool? enabled,
    String? provider,
    String? model,
    String? baseUrl,
    bool? hasApiKey,
  }) => AiCloudConfig(
    enabled: enabled ?? this.enabled,
    provider: provider ?? this.provider,
    model: model ?? this.model,
    baseUrl: baseUrl ?? this.baseUrl,
    hasApiKey: hasApiKey ?? this.hasApiKey,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'provider': provider,
    'model': model,
    'base_url': baseUrl,
  };

  static AiCloudConfig fromJson(Map<String, dynamic> json) => AiCloudConfig(
    enabled: json['enabled'] == true,
    provider: (json['provider'] as String?) ?? '',
    model: (json['model'] as String?) ?? '',
    baseUrl: (json['base_url'] as String?) ?? '',
  );
}

/// 密钥存储抽象（测试可替换成内存实现）。
abstract interface class AiSecretStore {
  Future<bool> hasApiKey();
  Future<void> saveApiKey(String key);
  Future<String?> readApiKey();
  Future<void> clearApiKey();
}

/// 用 AES-256-GCM 加密后写 flutter_secure_storage 的实现。
///
/// 关键点：
/// - **主密钥不落盘**：每次启动从 secure storage 读一个随机 32 字节的种子，
///   再用它派生 AES key；种子本身受 Android Keystore 保护。
/// - 明文密钥只在内存里出现，且不写日志（[toString] 永远打码）。
/// - GCM 保证密文被改动会解密失败（抛 [AiSecretError]），不会静默拿到垃圾。
class EncryptedAiSecretStore implements AiSecretStore {
  EncryptedAiSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _seedKey = 'ai_master_seed_v1';
  static const _cipherKey = 'ai_api_key_v1';
  static const _nonceBytes = 12;

  final _random = Random.secure();

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  Future<SecretKey> _masterKey() async {
    var seed = await _storage.read(key: _seedKey);
    if (seed == null || seed.isEmpty) {
      seed = base64Encode(_randomBytes(32));
      await _storage.write(key: _seedKey, value: seed);
    }
    final bytes = base64Decode(seed);
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    return hkdf.deriveKey(
      secretKey: SecretKey(bytes),
      info: utf8.encode('paper-space/ai-api-key/v1'),
    );
  }

  @override
  Future<bool> hasApiKey() async {
    final raw = await _storage.read(key: _cipherKey);
    return raw != null && raw.isNotEmpty;
  }

  @override
  Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await clearApiKey();
      return;
    }
    final nonce = _randomBytes(_nonceBytes);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(trimmed),
      secretKey: await _masterKey(),
      nonce: nonce,
    );
    final packed = jsonEncode({
      'n': base64Encode(nonce),
      'c': base64Encode(box.cipherText),
      'm': base64Encode(box.mac.bytes),
    });
    await _storage.write(key: _cipherKey, value: packed);
  }

  @override
  Future<String?> readApiKey() async {
    final raw = await _storage.read(key: _cipherKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(
          base64Decode(json['c'] as String),
          nonce: base64Decode(json['n'] as String),
          mac: Mac(base64Decode(json['m'] as String)),
        ),
        secretKey: await _masterKey(),
      );
      return utf8.decode(clear);
    } on SecretBoxAuthenticationError {
      // 密文被改动 / 主密钥换了：当作「没有密钥」，让用户重填，而不是崩溃。
      throw const AiSecretError('保存的密钥无法解密，请在设置里重新填写');
    } on FormatException {
      throw const AiSecretError('保存的密钥格式损坏，请在设置里重新填写');
    }
  }

  @override
  Future<void> clearApiKey() => _storage.delete(key: _cipherKey);
}

class AiSecretError implements Exception {
  const AiSecretError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 内存实现（单元测试用，不碰平台通道）。
class InMemoryAiSecretStore implements AiSecretStore {
  String? _key;

  @override
  Future<bool> hasApiKey() async => _key != null && _key!.isNotEmpty;

  @override
  Future<String?> readApiKey() async => _key;

  @override
  Future<void> saveApiKey(String key) async => _key = key.trim();

  @override
  Future<void> clearApiKey() async => _key = null;
}
