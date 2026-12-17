import 'sync_models.dart';

/// 刷题图片资产文件名：`practice_asset.<sha256>.b64`。
///
/// 资产文件与同步包分开存，避免题目内嵌图片把主包撑大；
/// 文件名只含内容哈希，所有受支持介质都把内容当 UTF-8 文本（内部是加密后的 base64）。
final RegExp _practiceAssetName = RegExp(
  r'^practice_asset\.[0-9a-f]{64}\.b64$',
);

bool isPracticeAssetName(String name) => _practiceAssetName.hasMatch(name);

/// 可选能力：按文件名读写刷题图片资产。
///
/// Folder / WebDAV / GitHub / Gitee 都实现；SAF 只用手动同步、不用于刷题同步。
/// 资产名由 [isPracticeAssetName] 校验，调用方不得传路径分隔符。
abstract interface class SyncAssetProvider {
  /// 资产是否已在远端存在（图片内容寻址，存在即可跳过上传）。
  Future<bool> hasAsset(String name);

  /// 读取资产原始文本；不存在返回 null。
  Future<String?> readAsset(String name);

  /// 写入/覆盖一份资产文本。
  Future<void> writeAsset(String name, String content);
}

/// 同步介质抽象：只管「把一段文本读出来 / 写下去」，不碰加密与合并。
///
/// 目录里每个设备各写一份包（paper_space.设备ID.sync.json），互不覆盖：
/// 这样两台设备轮流同步不会把对方那份冲掉。
abstract interface class SyncProvider {
  /// 稳定标识，写进设置里（folder / webdav）。
  String get id;

  /// 给人看的名字，例如「同步文件夹」。
  String get label;

  /// 当前配置是否可用（目录是否存在）。
  Future<bool> isReady();

  /// 读出目录里所有可读的包（含明文头与密文原文）。坏文件跳过。
  Future<List<SyncStoredPackage>> readAll();

  /// 写入本端包（覆盖本设备那一份）。
  Future<void> writeLocal(String deviceId, String text);
}

/// 一份对端包：明文头 + 密文原文。
class SyncStoredPackage {
  const SyncStoredPackage({required this.info, required this.text});

  final SyncRemoteInfo info;
  final String text;
}

/// 对端包的可展示摘要（不含内容）。
class SyncRemoteInfo {
  const SyncRemoteInfo({
    required this.deviceId,
    required this.deviceName,
    required this.exportedAt,
    required this.rowCounts,
    required this.schemaVersion,
    this.scope = syncScopeFull,
  });

  final String deviceId;
  final String deviceName;
  final DateTime exportedAt;
  final Map<String, int> rowCounts;
  final int schemaVersion;
  final String scope;

  String get summary {
    final notes = rowCounts['notes'] ?? 0;
    final cards = rowCounts['cards'] ?? 0;
    if (scope == syncScopeProgress) return '仅进度 · $cards 张卡片';
    if (scope == syncScopePractice) {
      if ((rowCounts['incremental'] ?? 0) > 0) return '刷题增量同步';
      final banks = rowCounts['banks'] ?? 0;
      return '刷题同步 · $banks 个题库';
    }
    return '$notes 篇笔记 · $cards 张卡片';
  }

  bool get isProgressOnly => scope == syncScopeProgress;

  static SyncRemoteInfo fromEnvelope(SyncEnvelope envelope) => SyncRemoteInfo(
    deviceId: envelope.deviceId,
    deviceName: envelope.deviceName,
    exportedAt: envelope.exportedAt,
    rowCounts: envelope.rowCounts,
    schemaVersion: envelope.schemaVersion,
    scope: envelope.scope,
  );

  /// 读文本头；格式不对返回 null（摘要不该让整页失败）。
  static SyncRemoteInfo? tryParse(String text) {
    try {
      return fromEnvelope(decodeSyncEnvelope(text));
    } on SyncFormatException {
      return null;
    } on FormatException {
      return null;
    }
  }
}

/// 账号/口令被服务端拒绝（401/403）。
class SyncAuthException implements Exception {
  const SyncAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 介质可达性 / IO 错误的统一包装。
class SyncIoException implements Exception {
  const SyncIoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 兜底：把任意异常折成可展示文案（不带本机路径）。
String describeSyncError(Object error) {
  if (error is SyncIoException ||
      error is SyncFormatException ||
      error is SyncPassphraseException ||
      error is SyncAuthException ||
      error is FormatException) {
    return error.toString();
  }
  return '同步失败：${error.runtimeType}';
}
