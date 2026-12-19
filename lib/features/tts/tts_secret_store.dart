import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Azure Speech Key 单独存 secure storage，绝不进 app_settings、备份或同步。
abstract interface class TtsSecretStore {
  Future<String?> readAzureKey();
  Future<void> saveAzureKey(String key);
  Future<void> clearAzureKey();
}

class SecureTtsSecretStore implements TtsSecretStore {
  SecureTtsSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _azureKeyKey = 'tts_azure_speech_key_v1';

  @override
  Future<String?> readAzureKey() => _storage.read(key: _azureKeyKey);

  @override
  Future<void> saveAzureKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await clearAzureKey();
      return;
    }
    await _storage.write(key: _azureKeyKey, value: trimmed);
  }

  @override
  Future<void> clearAzureKey() => _storage.delete(key: _azureKeyKey);
}

/// 单元测试用，不接触平台通道。
class InMemoryTtsSecretStore implements TtsSecretStore {
  String? _azureKey;

  @override
  Future<String?> readAzureKey() async => _azureKey;

  @override
  Future<void> saveAzureKey(String key) async {
    final trimmed = key.trim();
    _azureKey = trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> clearAzureKey() async => _azureKey = null;
}
