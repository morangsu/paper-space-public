import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';

/// 同步相关的本机设置：都存 app_settings 的键值表，不新增 schema。
class SyncSettings {
  const SyncSettings({
    required this.deviceId,
    required this.deviceName,
    this.medium = 'saf',
    this.webdavUrl = '',
    this.webdavUser = '',
    this.webdavPassword = '',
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
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastPeerName: lastPeerName ?? this.lastPeerName,
      );
}

class SyncSettingsRepository {
  SyncSettingsRepository(this._db);

  final AppDatabase _db;

  static const _deviceIdKey = 'sync_device_id';
  static const _deviceNameKey = 'sync_device_name';
  static const _mediumKey = 'sync_medium';
  static const _webdavUrlKey = 'sync_webdav_url';
  static const _webdavUserKey = 'sync_webdav_user';
  static const _webdavPasswordKey = 'sync_webdav_password';
  static const _lastSyncKey = 'sync_last_at';
  static const _lastPeerKey = 'sync_last_peer';

  Future<SyncSettings> load() async {
    final rows = await _db.customSelect('SELECT key, value FROM app_settings').get();
    final values = <String, String>{
      for (final row in rows) row.read<String>('key'): row.read<String>('value'),
    };
    final lastRaw = values[_lastSyncKey];
    return SyncSettings(
      deviceId: values[_deviceIdKey] ?? '',
      deviceName: values[_deviceNameKey] ?? '本机',
      medium: values[_mediumKey] ?? 'saf',
      webdavUrl: values[_webdavUrlKey] ?? '',
      webdavUser: values[_webdavUserKey] ?? '',
      webdavPassword: values[_webdavPasswordKey] ?? '',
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

  Future<void> saveWebDav({required String url, required String user, required String password}) async {
    await _put(_webdavUrlKey, url.trim());
    await _put(_webdavUserKey, user.trim());
    await _put(_webdavPasswordKey, password);
  }

  Future<void> clearWebDav() async {
    await _put(_webdavUrlKey, '');
    await _put(_webdavUserKey, '');
    await _put(_webdavPasswordKey, '');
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
}
