import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/settings/reminder_settings.dart';

/// 复习提醒的纯逻辑（v3.12）。
///
/// 不测「通知是否真的弹出来」——那要真机 + 系统权限，单测做不了。
/// 这里锁死两件最容易写错、又最影响体验的事：
///   1. 下一次触发时刻怎么算（跨天、改时间后立刻重排）
///   2. 设置的读写与坏值兜底
void main() {
  group('ReminderSettings.nextOccurrence', () {
    test('今天这个点还没到 → 今天', () {
      const s = ReminderSettings(hour: 20, minute: 0);
      final now = DateTime(2026, 12, 14, 9, 30);
      expect(s.nextOccurrence(now), DateTime(2026, 12, 14, 20, 0));
    });

    test('今天这个点已经过了 → 明天', () {
      const s = ReminderSettings(hour: 20, minute: 0);
      final now = DateTime(2026, 12, 14, 21, 30);
      expect(s.nextOccurrence(now), DateTime(2026, 12, 15, 20, 0));
    });

    test('正好等于当前时刻 → 明天（严格晚于，否则会立刻触发）', () {
      const s = ReminderSettings(hour: 20, minute: 0);
      final now = DateTime(2026, 12, 14, 20, 0);
      expect(s.nextOccurrence(now), DateTime(2026, 12, 15, 20, 0));
    });

    test('跨月与跨年', () {
      const s = ReminderSettings(hour: 7, minute: 5);
      expect(
        s.nextOccurrence(DateTime(2026, 12, 31, 23, 59)),
        DateTime(2027, 1, 1, 7, 5),
      );
    });

    test('label 补零', () {
      expect(const ReminderSettings(hour: 7, minute: 5).label, '07:05');
      expect(const ReminderSettings(hour: 20, minute: 0).label, '20:00');
      expect(const ReminderSettings(hour: 0, minute: 0).label, '00:00');
    });

    test('默认关闭且 20:00', () {
      const s = ReminderSettings();
      expect(s.enabled, isFalse);
      expect(s.label, '20:00');
    });
  });

  group('ReminderSettingsRepository', () {
    late AppDatabase db;
    late ReminderSettingsRepository repo;

    setUp(() {
      db = AppDatabase.inMemory();
      repo = ReminderSettingsRepository(db);
    });
    tearDown(() async => db.close());

    test('默认值：关闭 + 20:00', () async {
      final s = await repo.load();
      expect(s.enabled, isFalse);
      expect(s.hour, 20);
      expect(s.minute, 0);
    });

    test('存了能读回', () async {
      await repo.save(const ReminderSettings(enabled: true, hour: 7, minute: 30));
      final s = await repo.load();
      expect(s.enabled, isTrue);
      expect(s.hour, 7);
      expect(s.minute, 30);
    });

    test('坏值回落默认，不会把提醒钉在 25 点', () async {
      // 直接写脏数据（模拟手改库 / 旧版本遗留）。
      for (final e in {'reminder_hour': '99', 'reminder_minute': '-5'}.entries) {
        await db.into(db.appSettings).insertOnConflictUpdate(
              AppSettingsCompanion.insert(key: e.key, value: e.value),
            );
      }
      final s = await repo.load();
      expect(s.hour, 23, reason: '99 应被 clamp 到 23');
      expect(s.minute, 0, reason: '-5 应被 clamp 到 0');
    });

    test('非数字也回落', () async {
      await db.into(db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(key: 'reminder_hour', value: 'abc'),
          );
      expect((await repo.load()).hour, 20);
    });
  });
}
