import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 刷题同步独立使用的凭据存储。
///
/// 与 FSRS 的 [SyncSecretStore] 完全分开：即使两套同步都配了 WebDAV/GitHub，
/// 密码/Token 也各存各的键，互不覆盖。
abstract interface class PracticeSyncSecretStore {
  Future<String?> readWebDavPassword();
  Future<void> saveWebDavPassword(String password);
  Future<void> clearWebDavPassword();
  Future<String?> readHostToken(String host);
  Future<void> saveHostToken(String host, String token);
  Future<void> clearHostToken(String host);
}

class SecurePracticeSyncSecretStore implements PracticeSyncSecretStore {
  SecurePracticeSyncSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _webdavPasswordKey = 'practice_sync_webdav_password_v1';
  static const _hostTokenPrefix = 'practice_sync_host_token_v1_';

  @override
  Future<String?> readWebDavPassword() =>
      _storage.read(key: _webdavPasswordKey);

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
  Future<void> clearWebDavPassword() =>
      _storage.delete(key: _webdavPasswordKey);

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

/// 单元测试用内存实现（不碰平台通道）。
class InMemoryPracticeSyncSecretStore implements PracticeSyncSecretStore {
  String? _webdavPassword;
  final Map<String, String> _tokens = {};

  @override
  Future<String?> readWebDavPassword() async => _webdavPassword;

  @override
  Future<void> saveWebDavPassword(String password) async {
    final trimmed = password.trim();
    _webdavPassword = trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> clearWebDavPassword() async => _webdavPassword = null;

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
