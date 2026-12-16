import 'dart:convert';

import '../../core/db/database.dart';
import '../settings/backup_models.dart';
import '../settings/export_service.dart';
import 'sync_crypto.dart';
import 'sync_merge_service.dart';
import 'sync_models.dart';
import 'sync_progress.dart';
import 'sync_provider.dart';
import 'sync_settings.dart';

/// 合并对端的结果。
class SyncPullResult {
  const SyncPullResult({
    required this.at,
    required this.peer,
    required this.report,
    this.otherPeers = 0,
    this.warnings = const [],
  });

  final DateTime at;
  final SyncRemoteInfo peer;
  final SyncMergeReport report;
  final int otherPeers;
  final List<String> warnings;
}

/// 推送本机的结果。
class SyncPushResult {
  const SyncPushResult({required this.at, required this.bytes, required this.rows});

  final DateTime at;
  final int bytes;
  final Map<String, int> rows;

  int get totalRows => rows.values.fold(0, (sum, value) => sum + value);
}

/// 同步编排（附录 I）。
///
/// 两步分开：先「合并对端」再「保存本机」，因为 Android 的 SAF 每次都要用户选一次文件；
/// 口令只在这一次调用的内存里，不落盘、不写日志、不进诊断环。
class SyncService {
  SyncService(
    this._db, {
    SyncSettingsRepository? settings,
    ExportService? exportService,
    SyncMergeService? mergeService,
  })  : _settings = settings ?? SyncSettingsRepository(_db),
        _export = exportService ?? ExportService(_db),
        _merge = mergeService ?? SyncMergeService(_db);

  final AppDatabase _db;
  final SyncSettingsRepository _settings;
  final ExportService _export;
  final SyncMergeService _merge;

  /// 读一个对端包并合并进本机。
  Future<SyncPullResult> pullNow({
    required String passphrase,
    required SyncProvider provider,
  }) async {
    _checkPassphrase(passphrase);
    final deviceId = await _settings.ensureDeviceId();
    final settings = await _settings.load();
    final at = DateTime.now();
    if (settings.medium == 'github' || settings.medium == 'gitee') {
      if (settings.scope != syncScopeProgress) {
        throw const FormatException('GitHub/Gitee 只用于「仅复习进度」同步，请先在同步范围里切到仅复习进度');
      }
    }

    // 老库里可能还有 uid 为 NULL 的行，先补齐，合并才认得对同一篇笔记。
    await backfillNoteUids(_db);

    final all = await provider.readAll();
    if (all.isEmpty) {
      throw const SyncIoException('没有选中同步文件');
    }
    final peers = [
      for (final pkg in all)
        if (pkg.info.deviceId != deviceId) pkg,
    ]..sort((a, b) => b.info.exportedAt.compareTo(a.info.exportedAt));
    if (peers.isEmpty) {
      throw const SyncIoException('选中的是本机自己的包，请选对端那份');
    }

    final newest = peers.first;
    if (newest.info.schemaVersion > backupSchemaVersion) {
      throw FormatException('对端数据来自更新的版本（schema ${newest.info.schemaVersion}），请先升级本机 App');
    }
    final envelope = decodeSyncEnvelope(newest.text);
    if (envelope.scope != settings.scope) {
      throw const FormatException('同步包范围与本机设置不一致：完整包和仅进度包不能混用');
    }
    final clear = await openSyncPayload(passphrase: passphrase, envelope: envelope);
    final decoded = jsonDecode(utf8.decode(clear));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('同步包内容不是 JSON 对象');
    }
    final report = await _merge.merge(decoded);
    await _settings.markSynced(at, peerName: newest.info.deviceName);

    return SyncPullResult(
      at: at,
      peer: newest.info,
      report: report,
      otherPeers: peers.length - 1,
      warnings: [
        if (peers.length > 1) '遇到 ${peers.length} 个对端包，本次只合并了最新的一份',
        ...report.warnings,
      ],
    );
  }

  /// 导出本机全量、加密、交给介质写出去。
  Future<SyncPushResult> pushNow({
    required String passphrase,
    required SyncProvider provider,
  }) async {
    _checkPassphrase(passphrase);
    final deviceId = await _settings.ensureDeviceId();
    final settings = await _settings.load();
    final at = DateTime.now();
    if (settings.medium == 'github' || settings.medium == 'gitee') {
      if (settings.scope != syncScopeProgress) {
        throw const FormatException('GitHub/Gitee 只用于「仅复习进度」同步，请先在同步范围里切到仅复习进度');
      }
    }
    await backfillNoteUids(_db);

    final package = settings.scope == syncScopeProgress
        ? await buildProgressPackage(_db, now: at)
        : await _export.buildPackage(now: at);
    // 仅进度包用紧凑 JSON：几千张卡时体积压在 1 MB 以下，避开大文件下载/上传限制；
    // 完整备份包保持原有缩进格式，确保与已有同步包/测试一致。
    final payload = utf8.encode(
      settings.scope == syncScopeProgress
          ? jsonEncode(package)
          : const JsonEncoder.withIndent('  ').convert(package),
    );
    final rows = <String, int>{};
    if (settings.scope == syncScopeProgress) {
      for (final key in const ['decks', 'notes', 'cards', 'review_logs', 'daily_counters']) {
        final list = package[key];
        if (list is List) rows[key] = list.length;
      }
    } else {
      final manifest = package['manifest'];
      if (manifest is Map && manifest['tables'] is Map) {
        (manifest['tables'] as Map).forEach((key, value) {
          if (value is num) rows['$key'] = value.toInt();
        });
      }
    }
    final envelope = await sealSyncPayload(
      passphrase: passphrase,
      payload: payload,
      deviceId: deviceId,
      deviceName: settings.deviceName,
      exportedAt: at.toUtc(),
      rowCounts: rows,
      schemaVersion: backupSchemaVersion,
      scope: settings.scope,
    );
    final text = encodeSyncEnvelope(envelope);
    await provider.writeLocal(deviceId, text);
    await _settings.markSynced(at);

    return SyncPushResult(at: at, bytes: text.length, rows: rows);
  }

  void _checkPassphrase(String passphrase) {
    if (passphrase.trim().length < 6) {
      throw ArgumentError('同步口令至少 6 位');
    }
  }
}
