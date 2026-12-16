import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// WebDAV 密码的存储抽象（与 AI 密钥同一套 secure storage）。
///
/// 为什么单独抽象：SyncSettingsRepository 在单元测试里用内存库，
/// 不碰平台通道；生产实现走 flutter_secure_storage（Android 上是
/// Keystore 保护的存储），测试用内存实现。
abstract interface class SyncSecretStore {
  Future<String?> readWebDavPassword();
  Future<void> saveWebDavPassword(String password);
  Future<void> clearWebDavPassword();
  Future<String?> readHostToken(String host);
  Future<void> saveHostToken(String host, String token);
  Future<void> clearHostToken(String host);
}

/// flutter_secure_storage 实现：密码不再写 app_settings，
/// 因此不会进 SQLite 文件、不会被 Android 自动备份带走（备份排除同值，但明文已经不在库里）。
class SecureSyncSecretStore implements SyncSecretStore {
  SecureSyncSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _webdavPasswordKey = 'sync_webdav_password_v1';
  static const _hostTokenPrefix = 'sync_host_token_v1_';

  @override
  Future<String?> readWebDavPassword() => _storage.read(key: _webdavPasswordKey);

  @override
  Future<void> saveWebDavPassword(String password) async {
    final trimmed = password.trim();
    if (trimmed.isEmpty) {
      await clearWebDavPassword();
      return;
    }
    await _storage.write(key: _webdavPasswordKey, value: trimmed);
  }

  @override
  Future<void> clearWebDavPassword() => _storage.delete(key: _webdavPasswordKey);

  @override
  Future<String?> readHostToken(String host) =>
      _storage.read(key: '$_hostTokenPrefix$host');

  @override
  Future<void> saveHostToken(String host, String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await clearHostToken(host);
      return;
    }
    await _storage.write(key: '$_hostTokenPrefix$host', value: trimmed);
  }

  @override
  Future<void> clearHostToken(String host) =>
      _storage.delete(key: '$_hostTokenPrefix$host');
}

/// 内存实现（单元测试用，不碰平台通道）。
class InMemorySyncSecretStore implements SyncSecretStore {
  String? _password;
  final Map<String, String> _tokens = {};

  @override
  Future<String?> readWebDavPassword() async => _password;

  @override
  Future<void> saveWebDavPassword(String password) async {
    final trimmed = password.trim();
    _password = trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> clearWebDavPassword() async => _password = null;

  @override
  Future<String?> readHostToken(String host) async => _tokens[host];

  @override
  Future<void> saveHostToken(String host, String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      _tokens.remove(host);
    } else {
      _tokens[host] = trimmed;
    }
  }

  @override
  Future<void> clearHostToken(String host) async => _tokens.remove(host);
}
