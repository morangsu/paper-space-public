import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/db/database.dart';

/// 只做导出（§8/Q8 决定：恢复留到 M1b）。
/// 输出一份人类可读 JSON：decks / notes / cards / review_logs / daily_counters / settings。
class ExportService {
  ExportService(this._db);

  final AppDatabase _db;

  Future<File> exportJson() async {
    final now = DateTime.now();
    final payload = <String, dynamic>{
      'format': 'paper_space.backup.v1',
      'exported_at': now.toUtc().toIso8601String(),
      'fsrs_engine': 'dart-fsrs 2.0.1 (FSRS-6)',
      'decks': await _rows('SELECT * FROM decks'),
      'notes': await _rows('SELECT * FROM notes'),
      'cards': await _rows('SELECT * FROM cards'),
      'review_logs': await _rows('SELECT * FROM review_logs'),
      'daily_counters': await _rows('SELECT * FROM daily_counters'),
      'settings': await _rows('SELECT * FROM app_settings'),
    };
    final dir = await getApplicationSupportDirectory();
    final outDir = Directory(p.join(dir.path, 'exports'));
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }
    final stamp = now.toUtc().toIso8601String().replaceAll(':', '').split('.').first;
    final file = File(p.join(outDir.path, 'paper_space-$stamp.json'));
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    return file;
  }

  Future<List<Map<String, dynamic>>> _rows(String sql) async {
    final result = await _db.customSelect(sql).get();
    return [for (final row in result) row.data];
  }
}
