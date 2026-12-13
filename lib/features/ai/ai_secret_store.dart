import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 云端 AI 厂商（§3.8 修订：只保留 DeepSeek 与自定义，不再提供 GPT / Claude）。
///
/// 厂商与模型是**两件事**：厂商决定 Base URL 与默认模型，模型名单独填写；
/// 预设值只是「换了厂商就自动填好」，用户仍可在模型名里改成别的（如 deepseek-v4-pro）。
enum AiProvider {
  deepseek(
    'deepseek',
    'DeepSeek',
    'https://api.deepseek.com/v1',
    'deepseek-flash',
  ),
  custom('custom', '自定义', '', '');

  const AiProvider(
    this.wire,
    this.label,
    this.defaultBaseUrl,
    this.defaultModel,
  );

  final String wire;
  final String label;

  /// 该厂商的默认 Base URL（自定义为空，必须手填）。
  final String defaultBaseUrl;

  /// 该厂商的默认模型 ID（自定义为空，必须手填）。
  final String defaultModel;

  static AiProvider fromWire(String? wire) =>
      wire == custom.wire ? custom : deepseek;
}

/// 把模型 ID 翻成人看的名字（DeepSeek 的 `deepseek-flash` 即 DeepSeek-V4.1-Flash）。
/// 只在界面上用，**发给模型的永远是 [AiCloudConfig.model] 里的 ID**。
String modelDisplayName(String modelId) => switch (modelId.trim()) {
  'deepseek-flash' => 'DeepSeek V4.1 Flash',
  'deepseek-v4-pro' => 'DeepSeek V4 Pro',
  final other => other,
};

/// 云端 AI 配置（明文部分，密钥不在这里）。
///
/// 密钥单独走 [AiSecretStore]：AES-256-GCM 加密后存 flutter_secure_storage
/// （Android 上就是 Keystore 保护的存储），**永不进数据库、永不进备份**。
class AiCloudConfig {
  const AiCloudConfig({
    this.enabled = false,
    this.provider = AiProvider.deepseek,
    this.model = '',
    this.baseUrl = '',
    this.hasApiKey = false,
  });

  /// 云端 AI 总开关，默认关（契约 §3.8）。
  final bool enabled;

  /// 厂商（DeepSeek / 自定义）。
  final AiProvider provider;

  /// 模型 ID（契约 §7.16：独立输入框）。空 = 跟随厂商默认。
  final String model;

  /// Base URL。空 = 跟随厂商默认。
  final String baseUrl;

  /// 是否有已保存的密钥（只暴露布尔，不回传明文）。
  final bool hasApiKey;

  /// 实际生效的模型 ID。
  String get effectiveModel =>
      model.trim().isEmpty ? provider.defaultModel : model.trim();

  /// 实际生效的 Base URL。
  String get effectiveBaseUrl =>
      baseUrl.trim().isEmpty ? provider.defaultBaseUrl : baseUrl.trim();

  /// 配置是否足够发起请求。
  bool get isReady =>
      enabled &&
      effectiveBaseUrl.isNotEmpty &&
      effectiveModel.isNotEmpty &&
      hasApiKey;

  AiCloudConfig copyWith({
    bool? enabled,
    AiProvider? provider,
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
    'provider': provider.wire,
    'model': model,
    'base_url': baseUrl,
  };

  static AiCloudConfig fromJson(Map<String, dynamic> json) => AiCloudConfig(
    enabled: json['enabled'] == true,
    provider: AiProvider.fromWire(json['provider'] as String?),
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
