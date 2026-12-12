import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';

/// 同步相关的本机设置：都存 app_settings 的键值表，不新增 schema。
class SyncSettings {
  const SyncSettings({
    required this.deviceId,
    required this.deviceName,
    this.lastSyncAt,
    this.lastPeerName,
  });

  final String deviceId;
  final String deviceName;
  final DateTime? lastSyncAt;
  final String? lastPeerName;

  SyncSettings copyWith({String? deviceName, DateTime? lastSyncAt, String? lastPeerName}) => SyncSettings(
        deviceId: deviceId,
        deviceName: deviceName ?? this.deviceName,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastPeerName: lastPeerName ?? this.lastPeerName,
      );
}

class SyncSettingsRepository {
  SyncSettingsRepository(this._db);

  final AppDatabase _db;

  static const _deviceIdKey = 'sync_device_id';
  static const _deviceNameKey = 'sync_device_name';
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
