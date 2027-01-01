import 'dart:convert';
import 'dart:typed_data';

import '../../core/db/database.dart';
import '../settings/backup_models.dart';
import '../settings/export_service.dart';
import 'sync_crypto.dart';
import 'sync_incremental.dart';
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
    this.mergedPeers = const [],
    this.skippedPeers = 0,
    this.warnings = const [],
  });

  final DateTime at;
  /// 这次合并的对端里最新的一份（兼容旧调用方/旧 UI）。
  final SyncRemoteInfo peer;
  final SyncMergeReport report;
  /// 除 [peer] 之外本次也合并了的对端数量。
  final int otherPeers;
  /// 本次实际合并过的全部对端包（按导出时间新→旧）。
  final List<SyncRemoteInfo> mergedPeers;
  /// 因为口令/范围/版本等原因跳过的对端包数量。
  final int skippedPeers;
  final List<String> warnings;
}

/// 推送本机的结果。
class SyncPushResult {
  const SyncPushResult({
    required this.at,
    required this.bytes,
    required this.rows,
    this.incremental = false,
    this.omittedRows = 0,
  });

  final DateTime at;
  final int bytes;
  final Map<String, int> rows;
  /// 本次是否只发了相对基线的变化。
  final bool incremental;
  /// 增量包相对完整进度包省下的行数（仅展示用）。
  final int omittedRows;

  int get totalRows => rows.values.fold(0, (sum, value) => sum + value);
}

/// 同步编排（附录 I）。
///
/// 两步分开：先「合并对端」再「保存本机」，因为 Android 的 SAF 每次都要用户选一次文件；
/// 口令只在这一次调用的内存里，不落盘、不写日志、不进诊断环。
/// 开启「启动自动同步」时口令才存进系统安全存储（见 SyncSettingsRepository）。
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

  /// 逐份合并所有对端包（按导出时间新→旧）。
  ///
  /// 解不开/范围不一致/版本过新的对端包跳过并记进警告；只剩一份时保持
  /// 原来「直接抛异常」的口径，方便 UI 告诉用户到底错在哪。
  Future<SyncPullResult> pullNow({
    required String passphrase,
    required SyncProvider provider,
    bool preserveActiveSessions = false,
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

    final merged = <SyncRemoteInfo>[];
    final reports = <SyncMergeReport>[];
    final warnings = <String>[];
    SyncPassphraseException? passphraseError;
    FormatException? formatError;
    Object? ioError;
    var skipped = 0;
    var state = await _settings.readPushState();
    final mergedAt = <String, int>{};
    final acks = <String, int>{};

    for (final pkg in peers) {
      final name = pkg.info.deviceName;
      if (pkg.info.schemaVersion > backupSchemaVersion) {
        formatError = FormatException('对端数据来自更新的版本（schema ${pkg.info.schemaVersion}），请先升级本机 App');
        skipped++;
        if (peers.length > 1) warnings.add('$name 的包来自更新版本，已跳过');
        continue;
      }
      final SyncEnvelope envelope;
      try {
        envelope = decodeSyncEnvelope(pkg.text);
      } on SyncFormatException catch (e) {
        formatError = FormatException(e.message);
        skipped++;
        warnings.add('$name 的包格式不对，已跳过');
        continue;
      }
      if (envelope.scope != settings.scope) {
        formatError = const FormatException('同步包范围与本机设置不一致：完整包和仅进度包不能混用');
        skipped++;
        warnings.add('$name 的包范围与本机不一致，已跳过');
        continue;
      }
      final Uint8List clear;
      try {
        clear = await openSyncPayload(passphrase: passphrase, envelope: envelope);
      } on SyncPassphraseException catch (e) {
        passphraseError = e;
        skipped++;
        warnings.add('$name 的包解不开（口令不一致或文件被改过），已跳过');
        continue;
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(clear));
      } on FormatException {
        formatError = const FormatException('同步包内容不是合法 JSON');
        skipped++;
        continue;
      }
      if (decoded is! Map<String, dynamic>) {
        formatError = const FormatException('同步包内容不是 JSON 对象');
        skipped++;
        continue;
      }

      final SyncMergeReport report;
      try {
        report = await _merge.merge(
          decoded,
          preserveActiveSessions: preserveActiveSessions,
        );
      } on FormatException catch (e) {
        formatError = e;
        skipped++;
        warnings.add('$name 的包无法合并：${e.message}');
        continue;
      } on Object catch (e) {
        ioError = e;
        skipped++;
        warnings.add('$name 的包合并失败，已跳过');
        continue;
      }
      merged.add(pkg.info);
      reports.add(report);
      for (final warning in report.warnings) {
        final tagged = '$name：$warning';
        if (!warnings.contains(tagged)) warnings.add(tagged);
      }

      // 增量确认：只有完整收到对方这个时间点的包，才记进「已合并」；
      // 增量包要求它的基线正好是我上次已完整合并的那一份，否则不确认，
      // 让对方下次发全量（不会漏数据）。
      final peerAt = pkg.info.exportedAt.millisecondsSinceEpoch;
      final incremental = decoded['incremental'] == true;
      final baseAt = (decoded['base_at'] as num?)?.toInt();
      final lastSeen = state.peerSeen[pkg.info.deviceId];
      final complete = !incremental || (baseAt != null && baseAt == lastSeen);
      if (complete) {
        mergedAt[pkg.info.deviceId] = peerAt;
        final ack = envelope.seen[deviceId];
        if (ack != null) acks[pkg.info.deviceId] = ack;
      } else {
        warnings.add('$name 发的是增量包，但本机没有对应基线，已合并变化并请对方下次发全量');
      }
    }

    if (merged.isEmpty) {
      if (passphraseError != null) throw passphraseError;
      if (formatError != null) throw formatError;
      if (ioError != null) throw ioError;
      throw const SyncIoException('没有可以合并的对端包');
    }

    state = state.withPeerSeen(mergedAt).withPeerAcks(acks);
    if (state.allPeersAckedPending()) {
      state = state.promotedIfAcked(state.pendingAt ?? 0);
    }
    await _settings.savePushState(state);

    final combined = SyncMergeReport.combine(reports);
    await _settings.markSynced(at, peerName: merged.first.deviceName);

    return SyncPullResult(
      at: at,
      peer: merged.first,
      report: combined,
      otherPeers: merged.length - 1,
      mergedPeers: merged,
      skippedPeers: skipped,
      warnings: warnings,
    );
  }

  /// 导出本机（全量或增量）、加密、交给介质写出去。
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

    var state = await _settings.readPushState();
    var package = settings.scope == syncScopeProgress
        ? await buildProgressPackage(_db, now: at)
        : await _export.buildPackage(now: at);
    var incremental = false;

    if (settings.scope == syncScopeProgress) {
      final full = package;
      final fingerprints = fingerprintsOfProgressPackage(full);
      if (settings.incremental &&
          state.hasBaseline &&
          state.baseUsableByAllPeers() &&
          state.baseline != null) {
        package = diffProgressPackage(
          full,
          state.baseline!,
          now: at,
          baseAtMs: state.baselineAt!.millisecondsSinceEpoch,
        );
        incremental = package['incremental'] == true;
      }
      state = state.copyWith(
        pendingAt: at.millisecondsSinceEpoch,
        pending: fingerprints,
      );
    }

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
    final fullRows = rows.values.fold<int>(0, (sum, v) => sum + v);
    final omittedRows = incremental && settings.scope == syncScopeProgress
        ? await _progressRowCount() - fullRows
        : 0;
    final envelope = await sealSyncPayload(
      passphrase: passphrase,
      payload: payload,
      deviceId: deviceId,
      deviceName: settings.deviceName,
      exportedAt: at.toUtc(),
      rowCounts: rows,
      schemaVersion: backupSchemaVersion,
      scope: settings.scope,
      seen: state.peerSeen,
    );
    final text = encodeSyncEnvelope(envelope);
    await provider.writeLocal(deviceId, text);
    await _settings.savePushState(state);
    await _settings.markSynced(at);

    return SyncPushResult(
      at: at,
      bytes: text.length,
      rows: rows,
      incremental: incremental,
      omittedRows: omittedRows < 0 ? 0 : omittedRows,
    );
  }

  /// 口令轮换：先用旧口令确认能解开现有包，再用新口令重新导出本机包。
  ///
  /// 其他设备需要输入新口令才能解开新包；它们手里的旧包在此之前仍可被
  /// 它们用旧口令合并（本机拉取时会跳过解不开的包并在结果里提示）。
  Future<SyncPushResult> rotatePassphrase({
    required String oldPassphrase,
    required String newPassphrase,
    required SyncProvider provider,
  }) async {
    _checkPassphrase(oldPassphrase);
    _checkPassphrase(newPassphrase);
    if (oldPassphrase.trim() == newPassphrase.trim()) {
      throw ArgumentError('新口令不能和旧口令一样');
    }
    final deviceId = await _settings.ensureDeviceId();
    final settings = await _settings.load();
    if (settings.medium == 'github' || settings.medium == 'gitee') {
      if (settings.scope != syncScopeProgress) {
        throw const FormatException('GitHub/Gitee 只用于「仅复习进度」同步，请先在同步范围里切到仅复习进度');
      }
    }
    final all = await provider.readAll();
    final candidates = [
      for (final pkg in all)
        if (pkg.info.deviceId == deviceId || pkg.info.schemaVersion <= backupSchemaVersion) pkg,
    ];
    // 介质里一份包都没有时无可验证：直接写一份新口令的包即可。
    var verified = candidates.isEmpty;
    for (final pkg in candidates) {
      try {
        final envelope = decodeSyncEnvelope(pkg.text);
        if (envelope.scope != settings.scope) continue;
        await openSyncPayload(passphrase: oldPassphrase, envelope: envelope);
        verified = true;
        break;
      } on SyncFormatException {
        continue;
      } on SyncPassphraseException {
        continue;
      }
    }
    if (!verified) {
      throw const SyncPassphraseException('旧口令验证失败（解不开任何一份现有同步包）');
    }
    // 重新加密本机包：强制全量，确保新口令下的第一份包自包含。
    final result = await _pushFull(passphrase: newPassphrase, provider: provider);
    final stored = await _settings.readStoredPassphrase();
    if (stored != null && stored.trim().isNotEmpty) {
      await _settings.saveStoredPassphrase(newPassphrase);
    }
    return result;
  }

  /// 强制全量推送（口令轮换/退回全量用）；会自动把增量基线重置为满状态。
  Future<SyncPushResult> _pushFull({
    required String passphrase,
    required SyncProvider provider,
  }) async {
    final deviceId = await _settings.ensureDeviceId();
    final settings = await _settings.load();
    final at = DateTime.now();
    await backfillNoteUids(_db);
    var state = await _settings.readPushState();
    final package = settings.scope == syncScopeProgress
        ? await buildProgressPackage(_db, now: at)
        : await _export.buildPackage(now: at);
    if (settings.scope == syncScopeProgress) {
      // 全量重发后旧基线作废：显式重建，避免 clearBaseline 与 set pending 相撞。
      state = SyncPushState(
        baselineAt: null,
        baseline: null,
        pendingAt: at.millisecondsSinceEpoch,
        pending: fingerprintsOfProgressPackage(package),
        peerSeen: state.peerSeen,
        peerAck: state.peerAck,
      );
    }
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
      seen: state.peerSeen,
    );
    final text = encodeSyncEnvelope(envelope);
    await provider.writeLocal(deviceId, text);
    await _settings.savePushState(state);
    await _settings.markSynced(at);
    return SyncPushResult(at: at, bytes: text.length, rows: rows);
  }

  Future<int> _progressRowCount() async {
    final rows = await _db.customSelect(
      'SELECT (SELECT COUNT(*) FROM decks WHERE deleted_at IS NULL) + '
      '(SELECT COUNT(*) FROM notes WHERE deleted_at IS NULL) + '
      '(SELECT COUNT(*) FROM cards WHERE deleted_at IS NULL) + '
      '(SELECT COUNT(*) FROM review_logs WHERE card_id IS NOT NULL) + '
      '(SELECT COUNT(*) FROM daily_counters) AS n',
    ).getSingle();
    return rows.read<int>('n');
  }

  void _checkPassphrase(String passphrase) {
    if (passphrase.trim().length < 6) {
      throw ArgumentError('同步口令至少 6 位');
    }
  }
}
