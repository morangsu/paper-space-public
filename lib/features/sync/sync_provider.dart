import 'sync_models.dart';

/// 设备 ID 是否可安全拼进同步文件名。
///
/// 刷题口令轮换会按对端设备 ID 删除旧包；对端包里的 ID 属于外部输入，
/// 必须在拼路径前限制字符集，避免路径穿越。
bool isSafeSyncDeviceId(String deviceId) =>
    RegExp(r'^[A-Za-z0-9._-]{1,128}$').hasMatch(deviceId);

/// 可选能力：删除某台设备在介质里的同步包。
///
/// 刷题口令轮换会先合并旧包，再删除旧口令的包并写入新包；Folder / WebDAV /
/// GitHub / Gitee 实现；SAF 不参与刷题同步。
abstract interface class SyncPackageDeleter {
  /// 删除该设备的同步包；不存在时视为成功。
  Future<void> deletePackage(String deviceId);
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
