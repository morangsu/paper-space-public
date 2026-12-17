import 'db/database.dart';

import 'package:drift/drift.dart';

/// “选项随机”开关的持久化（默认开，练习与复习共用）。
///
/// 存在主库 app_settings 里，不改 schema：这是一个全局 UI 偏好，
/// 不是刷题业务数据，因此不随刷题同步包/备份走。
abstract interface class OptionShuffleStore {
  Future<bool> load();
  Future<void> save(bool enabled);
}

class DriftOptionShuffleStore implements OptionShuffleStore {
  DriftOptionShuffleStore(this._db);

  final AppDatabase _db;

  static const key = 'option_shuffle_enabled_v1';

  @override
  Future<bool> load() async {
    final rows = await _db
        .customSelect(
          'SELECT value FROM app_settings WHERE key = ?',
          variables: [Variable.withString(key)],
        )
        .get();
    if (rows.isEmpty) return true;
    return rows.single.read<String>('value') != 'false';
  }

  @override
  Future<void> save(bool enabled) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: enabled ? 'true' : 'false',
          ),
        );
  }
}

class MemoryOptionShuffleStore implements OptionShuffleStore {
  MemoryOptionShuffleStore({bool initial = true}) : _enabled = initial;

  bool _enabled;

  @override
  Future<bool> load() async => _enabled;

  @override
  Future<void> save(bool enabled) async {
    _enabled = enabled;
  }
}

/// 用于不需要存储的测试/降级路径：读取默认值，写入不落盘。
class DefaultOptionShuffleStore implements OptionShuffleStore {
  const DefaultOptionShuffleStore({this.initial = true});

  final bool initial;

  @override
  Future<bool> load() async => initial;

  @override
  Future<void> save(bool enabled) async {}
}
