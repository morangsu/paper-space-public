import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';
import 'sync_secret_store.dart';
import 'sync_models.dart';

/// 同步相关的本机设置：都存 app_settings 的键值表，不新增 schema。
class SyncSettings {
  const SyncSettings({
    required this.deviceId,
    required this.deviceName,
    this.medium = 'saf',
    this.webdavUrl = '',
    this.webdavUser = '',
    this.webdavPassword = '',
    this.scope = syncScopeFull,
    this.lastSyncAt,
    this.lastPeerName,
  });

  final String deviceId;
  final String deviceName;

  /// saf / folder / webdav
  final String medium;
  final String webdavUrl;
  final String webdavUser;
  final String webdavPassword;
  /// full（完整备份）/ progress（仅复习进度）。
  final String scope;
  final DateTime? lastSyncAt;
  final String? lastPeerName;

  bool get hasWebDav => webdavUrl.trim().isNotEmpty && webdavUser.trim().isNotEmpty && webdavPassword.isNotEmpty;

  /// 页面展示用：密码只露最后 2 位。
  String get maskedWebDavPassword {
    if (webdavPassword.isEmpty) return '';
    if (webdavPassword.length <= 2) return '••';
    return '••••${webdavPassword.substring(webdavPassword.length - 2)}';
  }

  SyncSettings copyWith({
    String? deviceName,
    String? medium,
    String? webdavUrl,
    String? webdavUser,
    String? webdavPassword,
    String? scope,
    DateTime? lastSyncAt,
    String? lastPeerName,
  }) =>
      SyncSettings(
        deviceId: deviceId,
        deviceName: deviceName ?? this.deviceName,
        medium: medium ?? this.medium,
        webdavUrl: webdavUrl ?? this.webdavUrl,
        webdavUser: webdavUser ?? this.webdavUser,
        webdavPassword: webdavPassword ?? this.webdavPassword,
        scope: scope ?? this.scope,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastPeerName: lastPeerName ?? this.lastPeerName,
      );
}

class SyncSettingsRepository {
  SyncSettingsRepository(this._db, {SyncSecretStore? secrets})
    : _secrets = secrets ?? SecureSyncSecretStore();

  final AppDatabase _db;
  final SyncSecretStore _secrets;

  static const _deviceIdKey = 'sync_device_id';
  static const _deviceNameKey = 'sync_device_name';
  static const _mediumKey = 'sync_medium';
  static const _webdavUrlKey = 'sync_webdav_url';
  static const _webdavUserKey = 'sync_webdav_user';
  static const _webdavPasswordKey = 'sync_webdav_password';
  static const _scopeKey = 'sync_scope';
  static const _lastSyncKey = 'sync_last_at';
  static const _lastPeerKey = 'sync_last_peer';

  Future<SyncSettings> load() async {
    final rows = await _db.customSelect('SELECT key, value FROM app_settings').get();
    final values = <String, String>{
      for (final row in rows) row.read<String>('key'): row.read<String>('value'),
    };
    final lastRaw = values[_lastSyncKey];
    // 密码优先从 secure storage 读；旧版本留在 app_settings 里的明文密码
    // 首读迁移到 secure storage 并从库里清掉（迁移失败时退回旧值，功能不坏）。
    var password = await _readPasswordSafe();
    final legacy = values[_webdavPasswordKey];
    if (password == null && legacy != null && legacy.isNotEmpty) {
      password = legacy;
      try {
        await _secrets.saveWebDavPassword(legacy);
        await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: _webdavPasswordKey, value: ''),
        );
      } catch (_) {
        // 有意降级：安全存储不可用时密码暂留旧列，不阻断读取；下次再试。
      }
    }
    return SyncSettings(
      deviceId: values[_deviceIdKey] ?? '',
      deviceName: values[_deviceNameKey] ?? '本机',
      medium: values[_mediumKey] ?? 'saf',
      webdavUrl: values[_webdavUrlKey] ?? '',
      webdavUser: values[_webdavUserKey] ?? '',
      webdavPassword: password ?? '',
      scope: values[_scopeKey] == syncScopeProgress
          ? syncScopeProgress
          : syncScopeFull,
      lastSyncAt: lastRaw == null ? null : DateTime.tryParse(lastRaw)?.toLocal(),
      lastPeerName: values[_lastPeerKey],
    );
  }

  /// 首次读取时生成稳定设备 ID（UUID v4），写回后复用。
  Future<String> ensureDeviceId() async {
    final current = await load();
    if (current.deviceId.isNotEmpty) return current.deviceId;
    final id = const Uuid().v4();
    await _put(_deviceIdKey, id);
    return id;
  }

  Future<void> saveMedium(String medium) => _put(_mediumKey, medium);

  Future<void> saveScope(String scope) => _put(
    _scopeKey,
    scope == syncScopeProgress ? syncScopeProgress : syncScopeFull,
  );

  Future<void> saveWebDav({required String url, required String user, required String password}) async {
    await _put(_webdavUrlKey, url.trim());
    await _put(_webdavUserKey, user.trim());
    await _secrets.saveWebDavPassword(password);
    // 明文列永远清空：即使旧版本写过，也不再留任何密码在 SQLite 里。
    await _put(_webdavPasswordKey, '');
  }

  Future<void> clearWebDav() async {
    await _put(_webdavUrlKey, '');
    await _put(_webdavUserKey, '');
    await _put(_webdavPasswordKey, '');
    await _secrets.clearWebDavPassword();
  }

  Future<void> saveDeviceName(String name) => _put(_deviceNameKey, name.trim().isEmpty ? '本机' : name.trim());

  Future<void> markSynced(DateTime at, {String? peerName}) async {
    await _put(_lastSyncKey, at.toUtc().toIso8601String());
    if (peerName != null && peerName.isNotEmpty) {
      await _put(_lastPeerKey, peerName);
    }
  }

  Future<void> _put(String key, String value) =>
      _db.into(_db.appSettings).insertOnConflictUpdate(AppSettingsCompanion.insert(key: key, value: value));

  Future<String?> _readPasswordSafe() async {
    try {
      return await _secrets.readWebDavPassword();
    } catch (_) {
      // 有意降级：安全存储读取失败按「没有已存密码」处理，用户可重填。
      return null;
    }
  }
}
