import '../../core/db/database.dart';
import '../review/mix_review.dart';

/// 混合复习的用户设置（v3.0.1 契约 §2.6）。
///
/// 复用 app_settings 键值表，**不新增表**——这是 v3.0.1「纯查询 + UI」的承诺。
class MixSettingsStore {
  const MixSettingsStore(this._db);

  final AppDatabase _db;

  static const _modeKey = 'mix_quota_mode';
  static const _limitKey = 'mix_daily_limit';

  /// 默认 B 独立上限、50 张（契约：默认推荐 B）。
  Future<MixSettings> load() async {
    final rows = await _db.select(_db.appSettings).get();
    final map = {for (final row in rows) row.key: row.value};
    final limit = int.tryParse(map[_limitKey] ?? '');
    return MixSettings(
      mode: MixQuotaMode.fromWire(map[_modeKey]),
      // 坏值/缺省都回到 50；<=0 的解释留给 planMixedQueue（视为不限）。
      dailyLimit: limit ?? MixSettings.defaults.dailyLimit,
    );
  }

  Future<void> save(MixSettings settings) async {
    await _db.transaction(() async {
      await _put(_modeKey, settings.mode.wire);
      await _put(_limitKey, settings.dailyLimit.toString());
    });
  }

  Future<void> _put(String key, String value) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value),
        );
  }
}
