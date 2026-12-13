import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/db/database.dart';
import 'backup_models.dart';

/// 导出：带 manifest 的 v2 备份包（§10 导出清单）。
/// 恢复只做读取；恢复逻辑在 RestoreService。同步复用 buildPackage，不落盘。
class ExportService {
  ExportService(this._db);

  final AppDatabase _db;

  static const _tables = <String, String>{
    'decks': 'decks',
    'notes': 'notes',
    'cards': 'cards',
    'review_logs': 'review_logs',
    'daily_counters': 'daily_counters',
    'app_settings': 'app_settings',
    // format 3（阶段④）：AI 四张表。密钥不在库里，无需额外排除。
    'ai_sessions': 'ai_sessions',
    'ai_messages': 'ai_messages',
    'ai_memories': 'ai_memories',
    'ai_drafts': 'ai_drafts',
  };

  /// 纯构建：返回备份 JSON（不写文件）。同步打包与手动导出共用同一份结构。
  Future<Map<String, dynamic>> buildPackage({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final data = <String, List<Map<String, dynamic>>>{};
    final counts = <String, int>{};
    for (final entry in _tables.entries) {
      var rows = await _rows('SELECT * FROM ${entry.value}');
      // app_settings 里混着凭据与设备身份：导出前逐个剔除（见 backupExcludedSettingKeys）。
      if (entry.key == 'app_settings') {
        rows = [
          for (final row in rows)
            if (!backupExcludedSettingKeys.contains(row['key'])) row,
        ];
      }
      data[entry.key] = rows;
      counts[entry.key] = rows.length;
    }

    return <String, dynamic>{
      'format': 'paper_space.backup',
      'format_version': backupFormatVersion,
      'schema_version': backupSchemaVersion,
      'app_version': '1.0.0+1',
      'exported_at': at.toUtc().toIso8601String(),
      'fsrs_engine': 'dart-fsrs 2.0.1 (FSRS-6)',
      'manifest': {
        'app_version': '1.0.0+1',
        'exported_at': at.toUtc().toIso8601String(),
        'tables': counts,
      },
      ...data,
    };
  }

  Future<File> exportJson() async {
    final now = DateTime.now();
    final payload = await buildPackage(now: now);
    final dir = await getApplicationSupportDirectory();
    final outDir = Directory(p.join(dir.path, 'exports'));
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }
    final stamp = now
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .split('.')
        .first;
    final file = File(p.join(outDir.path, 'paper_space-$stamp.json'));
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
    );
    return file;
  }

  Future<List<Map<String, dynamic>>> _rows(String sql) async {
    final result = await _db.customSelect(sql).get();
    return [for (final row in result) row.data];
  }
}
