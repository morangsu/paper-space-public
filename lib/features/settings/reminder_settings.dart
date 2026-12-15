import 'package:drift/drift.dart' show Variable;

import '../../core/db/database.dart';

/// 复习提醒的设置（v3.12）。
///
/// 沿用 v3.0.1 起的惯例：**复用 app_settings 键值表，不新增 schema**。
/// 提醒是纯客户端偏好，没有跨设备同步语义（每台设备各自提醒才对）。
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.hour = 20,
    this.minute = 0,
  });

  /// 总开关。**默认关**——理由同 v3.2 的音频自动播放：
  /// 一个默认弹通知的 App 会让人第一时间去关权限。
  final bool enabled;

  /// 每天几点提醒（0–23）。
  final int hour;

  /// 每天几分提醒（0–59）。
  final int minute;

  /// 当天时刻；用于展示与算下一次触发。
  String get label =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  ReminderSettings copyWith({bool? enabled, int? hour, int? minute}) =>
      ReminderSettings(
        enabled: enabled ?? this.enabled,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
      );

  /// 下一次触发时刻（严格晚于 [now]）。
  ///
  /// 今天这个点还没到就今天，已经过了就明天——这样「改时间后立刻重排」
  /// 与「跨过零点」用的是同一套逻辑，不需要额外分支。
  DateTime nextOccurrence(DateTime now) {
    final local = now.toLocal();
    var at = DateTime(local.year, local.month, local.day, hour, minute);
    if (!at.isAfter(local)) {
      at = at.add(const Duration(days: 1));
    }
    return at;
  }
}

/// 提醒设置的读写。
class ReminderSettingsRepository {
  const ReminderSettingsRepository(this._db);

  final AppDatabase _db;

  static const _enabledKey = 'reminder_enabled';
  static const _hourKey = 'reminder_hour';
  static const _minuteKey = 'reminder_minute';

  Future<ReminderSettings> load() async {
    final rows = await _db
        .customSelect(
          'SELECT key, value FROM app_settings WHERE key IN (?, ?, ?)',
          variables: [
            Variable.withString(_enabledKey),
            Variable.withString(_hourKey),
            Variable.withString(_minuteKey),
          ],
        )
        .get();
    final map = {for (final r in rows) r.read<String>('key'): r.read<String>('value')};
    return ReminderSettings(
      enabled: map[_enabledKey] == 'true',
      // 坏值一律回落默认，避免一条脏配置把提醒钉在 25 点这种时刻。
      hour: _clampInt(map[_hourKey], 20, 0, 23),
      minute: _clampInt(map[_minuteKey], 0, 0, 59),
    );
  }

  Future<void> save(ReminderSettings s) async {
    await _db.transaction(() async {
      await _put(_enabledKey, s.enabled ? 'true' : 'false');
      await _put(_hourKey, s.hour.toString());
      await _put(_minuteKey, s.minute.toString());
    });
  }

  Future<void> _put(String key, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );

  static int _clampInt(String? raw, int fallback, int min, int max) {
    final parsed = int.tryParse(raw ?? '');
    if (parsed == null) return fallback;
    return parsed.clamp(min, max);
  }
}
