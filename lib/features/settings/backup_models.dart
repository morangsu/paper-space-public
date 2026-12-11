// 备份包的结构与恢复预览模型（§10）。

const int backupFormatVersion = 2;
const int backupSchemaVersion = 2;

class BackupManifest {
  const BackupManifest({
    required this.formatVersion,
    required this.schemaVersion,
    required this.appVersion,
    required this.exportedAt,
    required this.tables,
    this.fsrsEngine = '',
  });

  final int formatVersion;
  final int schemaVersion;
  final String appVersion;
  final DateTime? exportedAt;
  final Map<String, int> tables;
  final String fsrsEngine;

  /// 旧版（M1a 的 paper_space.backup.v1）没有 manifest → 视为 schema 1 / format 1。
  static BackupManifest parse(Map<String, dynamic> json) {
    final rawManifest = json['manifest'];
    final manifest = rawManifest is Map<String, dynamic> ? rawManifest : const <String, dynamic>{};
    final rawTables = manifest['tables'];
    final tables = <String, int>{};
    if (rawTables is Map) {
      rawTables.forEach((key, value) {
        if (value is num) tables['$key'] = value.toInt();
      });
    }
    final format = json['format'] as String? ?? '';
    final formatVersion = (json['format_version'] as num?)?.toInt() ??
        (json['schema_version'] != null ? 1 : (format == 'paper_space.backup.v1' ? 1 : backupFormatVersion));
    final exportedAtRaw = json['exported_at'] as String?;
    return BackupManifest(
      formatVersion: formatVersion,
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      appVersion: manifest['app_version'] as String? ?? 'unknown',
      exportedAt: exportedAtRaw == null ? null : DateTime.tryParse(exportedAtRaw),
      tables: tables,
      fsrsEngine: json['fsrs_engine'] as String? ?? '',
    );
  }

  bool get isLegacy => formatVersion < 2;
}

/// 恢复预览：让用户先看清会发生什么，再确认。
class RestorePreview {
  const RestorePreview({
    required this.manifest,
    required this.warnings,
    required this.decksNew,
    required this.decksMerged,
    required this.notesAccepted,
    required this.notesSkippedDuplicate,
    required this.cardsAccepted,
    required this.logsAccepted,
    required this.logsOrphaned,
    required this.countersMerged,
    required this.countersInserted,
  });

  final BackupManifest manifest;
  final List<String> warnings;
  final int decksNew;
  final int decksMerged;
  final int notesAccepted;
  final int notesSkippedDuplicate;
  final int cardsAccepted;
  final int logsAccepted;
  final int logsOrphaned;
  final int countersMerged;
  final int countersInserted;

  int get totalRows =>
      decksNew + notesAccepted + cardsAccepted + logsAccepted + countersMerged + countersInserted;
}

class RestoreReport {
  const RestoreReport({
    required this.decksNew,
    required this.decksMerged,
    required this.notesInserted,
    required this.notesSkipped,
    required this.cardsInserted,
    required this.cardsSkipped,
    required this.logsInserted,
    required this.logsOrphaned,
    required this.countersUpserted,
    required this.settingsApplied,
    required this.anomalies,
  });

  final int decksNew;
  final int decksMerged;
  final int notesInserted;
  final int notesSkipped;
  final int cardsInserted;
  final int cardsSkipped;
  final int logsInserted;
  final int logsOrphaned;
  final int countersUpserted;
  final int settingsApplied;
  final List<String> anomalies;

  List<String> get lines => [
    '科目：新建 $decksNew、合并 $decksMerged',
    '笔记：写入 $notesInserted、跳过重复 $notesSkipped',
    '卡片：写入 $cardsInserted、跳过 $cardsSkipped',
    '复习日志：写入 $logsInserted、孤儿归档 $logsOrphaned',
    '计数器：合并/写入 $countersUpserted',
    '设置：补入 $settingsApplied 项',
    if (anomalies.isNotEmpty) ...anomalies.map((a) => '异常：$a'),
  ];
}
