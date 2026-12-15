import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/db/database.dart';
import '../../core/app_version.dart';
import '../cards/media_store.dart';
import 'backup_bundle.dart';
import 'backup_models.dart';

/// 导出：带 manifest 的 v2 备份包（§10 导出清单）。
/// 恢复只做读取；恢复逻辑在 RestoreService。同步复用 buildPackage，不落盘。
class ExportService {
  ExportService(this._db, {this.media});

  final AppDatabase _db;

  /// 只有「本地备份包」需要图片；同步打包（buildPackage）刻意不碰它。
  final MediaStore? media;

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
      'app_version': appVersionString,
      'exported_at': at.toUtc().toIso8601String(),
      'fsrs_engine': 'dart-fsrs 2.0.1 (FSRS-6)',
      'manifest': {
        'app_version': appVersionString,
        'exported_at': at.toUtc().toIso8601String(),
        'tables': counts,
      },
      ...data,
    };
  }

  /// format 4：打包成 zip（data.json + media/）。
  ///
  /// 库里图片字段存的仍是 `media:<name>`，不需要改写 JSON，
  /// 恢复时把 media/ 里的文件按同名落回私有目录即可。
  Future<BackupBundle> buildBundle({DateTime? now}) async {
    final payload = await buildPackage(now: now);
    final store = media;
    final mediaFiles = <String, Uint8List>{};
    if (store != null) {
      final files = await store.readAll();
      for (final entry in files.entries) {
        mediaFiles[entry.key] = Uint8List.fromList(entry.value);
      }
      // 记一份图片张数，便于恢复预览时说清「带了几张图」。
      if (files.isNotEmpty) {
        final manifest = payload['manifest'];
        if (manifest is Map<String, dynamic>) {
          manifest['media'] = mediaFiles.length;
        }
      }
    }
    return BackupBundle(json: payload, media: mediaFiles);
  }

  /// 导出备份包文件（.paperbak，zip）。
  Future<File> exportBundleFile({DateTime? now}) async {
    final bundle = await buildBundle(now: now);
    return writeBundleFile(buildBundleBytes(bundle));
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
