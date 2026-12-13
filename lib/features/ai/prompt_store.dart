import 'package:drift/drift.dart' show Variable;

import '../../core/db/database.dart';

/// 可编辑的默认提示词（契约 §3.8 扩展）。
///
/// 设计取舍：
/// - **不新增表**：复用 `app_settings` 键值表，键前缀 `ai_prompt_`。
/// - **空值等于用默认**：用户没改过（或清空）时回落到 [PromptDefaults]，
///   这样加新入口时老用户不用迁移。
/// - **每个入口独立**：改「解释这张卡」不影响「简化表述」。
class PromptStore {
  PromptStore(this._db);

  final AppDatabase _db;

  /// 一个可编辑提示词的稳定标识 → 出厂默认值。
  ///
  /// 这把 key 是**持久化契约**：改了就会让用户的已存值失配，别随意重命名。
  static const Map<String, String> defaults = {
    // AI 首页四宫格 / 卡片详情「问 AI」的能力入口。
    'explain': '请把这张卡讲清楚：先说明它想考什么，再补充为什么是这样。',
    'similar': '照着这张卡再出两张同知识点的变体，正面提问、背面答案。',
    'simplify': '把这张卡的内容用更好懂的话重写一遍，保持知识点不变。',
    'gapCheck': '看看这些卡，指出我没覆盖到的相关知识点。',
    // 总览页「今日提示」里的「问问 AI」。
    'todayPlan': '帮我安排今天的复习：先问我几个关键问题（可用的时间、想不想学新卡），'
        '再给出一个具体到张数的安排。',
  };

  /// 人类可读的名字，用于设置页列表。
  static const Map<String, String> labels = {
    'explain': '解释这张卡',
    'similar': '生成相似卡',
    'simplify': '简化表述',
    'gapCheck': '查缺补漏',
    'todayPlan': '今日提示 · 问问 AI',
  };

  static String _key(String id) => 'ai_prompt_$id';

  /// 全部提示词（已合并用户自定义；没改过的用默认）。
  Future<Map<String, String>> loadAll() async {
    final rows = await _db
        .customSelect(
          "SELECT key, value FROM app_settings WHERE key LIKE 'ai_prompt_%'",
        )
        .get();
    final stored = <String, String>{
      for (final row in rows)
        row.read<String>('key').substring('ai_prompt_'.length):
            row.read<String>('value'),
    };
    return {
      for (final entry in defaults.entries)
        entry.key: (stored[entry.key]?.trim().isNotEmpty ?? false)
            ? stored[entry.key]!
            : entry.value,
    };
  }

  /// 单个提示词；没有自定义时回落到出厂默认。
  Future<String> load(String id) async {
    final fallback = defaults[id] ?? '';
    final rows = await _db
        .customSelect(
          'SELECT value FROM app_settings WHERE key = ?',
          variables: [Variable.withString(_key(id))],
        )
        .get();
    if (rows.isEmpty) return fallback;
    final value = rows.first.read<String>('value').trim();
    return value.isEmpty ? fallback : value;
  }

  /// 保存；传空串表示恢复默认（直接删掉这一行）。
  Future<void> save(String id, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == defaults[id]) {
      await _db.customStatement(
        'DELETE FROM app_settings WHERE key = ?',
        [_key(id)],
      );
      return;
    }
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: _key(id), value: trimmed),
        );
  }

  /// 这个提示词是否被用户改过。
  Future<bool> isCustomized(String id) async {
    final rows = await _db
        .customSelect(
          'SELECT value FROM app_settings WHERE key = ?',
          variables: [Variable.withString(_key(id))],
        )
        .get();
    return rows.isNotEmpty;
  }
}
