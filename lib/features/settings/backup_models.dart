// 备份包的结构与恢复预览模型（§10）。

/// 备份格式版本。
///
/// - format 2：M1a/M1b 的六张表（decks/notes/cards/review_logs/daily_counters/app_settings）。
/// - format 3（阶段④）：在 format 2 基础上**新增 AI 四张表**
///   （ai_sessions / ai_messages / ai_memories / ai_drafts），并明确排除设备绑定类设置。
/// - format 4（v3.1.1）：**落盘形态变了** —— 本地导出是 zip（data.json + media/ 图片），
///   不再是单文件 JSON。JSON 内部结构没变，所以 format 3 的包仍能恢复；
///   但 format 4 的包对旧版 App 是「一个解不开的二进制」，旧版会明确报错而不是静默读坏。
///
/// 兼容约定：旧 App 读到 format 3 会拒绝（它不认识 AI 表）；本 App 仍能恢复 format 2。
/// 同步链路不受影响：同步永远只传 data.json 那一段加密文本（图片不进同步）。
/// - format 5（v3.8）：cards 表新增 `starred` 列（收藏标记）。
///   旧包恢复时该列缺失 → 取 0（未收藏），所以 format 4 及更早的包仍可读。
const int backupFormatVersion = 5;

/// 备份里的 schema 版本，跟随数据库版本（DB 为 6 时这里必须是 6）。
///
/// format 2 时代写的是 3；恢复/同步的校验是「备份 schema 不得高于本机」，
/// 所以旧包（schema 3/4/5）在本机（6）上仍然通过。
///
/// v6（v3.0.1）只改了 `review_sessions`（deck_id 可空 + 按科目预留列），
/// **这张表不进备份**，所以包的**内容结构**没有变化，format 仍是 3；
/// 这个数字跟着 DB 走只是为了让「备份不得高于本机」的校验有意义。
const int backupSchemaVersion = 8;

/// 导出时必须剔除的 app_settings 键。
///
/// 两类：
/// 1. **凭据**：WebDAV 密码原先随 `SELECT * FROM app_settings` 原样进备份，
///    等于把明文密码写进每一份导出和同步包 —— 这里彻底排除。
/// 2. **设备身份与同步状态**：deviceId 是「这台设备是谁」，恢复到新机后会与旧机撞 ID，
///    导致两台真机互相把对方的包当成自己的而不再合并；同步时间戳同理属于本机状态。
///
/// 注：AI 云端密钥不在库里（走 Keystore），因此不在此列。
const Set<String> backupExcludedSettingKeys = {
  'sync_webdav_password',
  // WebDAV 地址/账号属于本机同步配置，且自定义地址恢复后可能把用户后续输入的密码
  // 引导到非预期端点；与 GitHub/Gitee 的仓库配置一样不随备份带走。
  'sync_webdav_url',
  'sync_webdav_user',
  // GitHub/Gitee 的 Token 走安全存储；仓库/分支/目录是本机同步配置，不随备份带走。
  'sync_github_repo',
  'sync_github_branch',
  'sync_github_directory',
  'sync_gitee_repo',
  'sync_gitee_branch',
  'sync_gitee_directory',
  'sync_device_id',
  // 设备名跟设备 ID 一样属于「这台设备是谁」，恢复/同步到新机不应冒用旧名。
  'sync_device_name',
  'sync_last_at',
  'sync_last_peer',
  // 同步范围（完整 / 仅进度）是这台设备自己的同步策略，不随备份带走。
  'sync_scope',
  // 启动自动同步开关、增量开关与增量基线都是本机同步状态。
  'sync_auto_sync',
  'sync_incremental',
  'sync_push_state_v1',
  // 云端 AI 的自定义 Base URL 与本机 Key 绑定；密钥本身不在备份里，端点也不应被
  // 外部备份静默改写（否则用户在新机填入 Key 时可能把 Key 发到非预期地址）。
  'ai_cloud_base_url',
};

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
    final manifest = rawManifest is Map<String, dynamic>
        ? rawManifest
        : const <String, dynamic>{};
    final rawTables = manifest['tables'];
    final tables = <String, int>{};
    if (rawTables is Map) {
      rawTables.forEach((key, value) {
        if (value is num) tables['$key'] = value.toInt();
      });
    }
    final format = json['format'] as String? ?? '';
    final formatVersion =
        (json['format_version'] as num?)?.toInt() ??
        (json['schema_version'] != null
            ? 1
            : (format == 'paper_space.backup.v1' ? 1 : backupFormatVersion));
    final exportedAtRaw = json['exported_at'] as String?;
    return BackupManifest(
      formatVersion: formatVersion,
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      appVersion: manifest['app_version'] as String? ?? 'unknown',
      exportedAt: exportedAtRaw == null
          ? null
          : DateTime.tryParse(exportedAtRaw),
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
    this.aiSessionsInserted = 0,
    this.aiSessionsSkipped = 0,
    this.aiMessagesInserted = 0,
    this.aiMemoriesInserted = 0,
    this.aiDraftsInserted = 0,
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

  /// format 3 的 AI 数据（旧包恒为 0）。
  final int aiSessionsInserted;
  final int aiSessionsSkipped;
  final int aiMessagesInserted;
  final int aiMemoriesInserted;
  final int aiDraftsInserted;

  int get totalRows =>
      decksNew +
      notesAccepted +
      cardsAccepted +
      logsAccepted +
      countersMerged +
      countersInserted;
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
    this.aiSessionsInserted = 0,
    this.aiSessionsSkipped = 0,
    this.aiMessagesInserted = 0,
    this.aiMemoriesInserted = 0,
    this.aiDraftsInserted = 0,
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

  /// format 3 的 AI 数据（旧包恒为 0）。
  final int aiSessionsInserted;
  final int aiSessionsSkipped;
  final int aiMessagesInserted;
  final int aiMemoriesInserted;
  final int aiDraftsInserted;

  List<String> get lines => [
    '科目：新建 $decksNew、合并 $decksMerged',
    '笔记：写入 $notesInserted、跳过重复 $notesSkipped',
    '卡片：写入 $cardsInserted、跳过 $cardsSkipped',
    '复习日志：写入 $logsInserted、孤儿归档 $logsOrphaned',
    '计数器：合并/写入 $countersUpserted',
    '设置：补入 $settingsApplied 项',
    if (aiSessionsInserted > 0 || aiSessionsSkipped > 0)
      'AI 会话：写入 $aiSessionsInserted、跳过 $aiSessionsSkipped',
    if (aiMessagesInserted > 0) 'AI 消息：写入 $aiMessagesInserted 条',
    if (aiMemoriesInserted > 0) 'AI 记忆：写入 $aiMemoriesInserted 条',
    if (aiDraftsInserted > 0) 'AI 草稿：写入 $aiDraftsInserted 张',
    if (anomalies.isNotEmpty) ...anomalies.map((a) => '异常：$a'),
  ];
}
