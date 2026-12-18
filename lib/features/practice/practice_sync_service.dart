import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../sync/sync_crypto.dart';
import '../sync/sync_models.dart';
import '../sync/sync_provider.dart';
import 'practice_database.dart';
import 'practice_models.dart';
import 'practice_sync_medium.dart';
import 'practice_sync_settings.dart';
import 'practice_sync_state.dart';

/// 一次刷题同步的结果（只统计刷题数据，不含 FSRS）。
class PracticeSyncReport {
  const PracticeSyncReport({
    required this.at,
    required this.peersMerged,
    required this.peersSkipped,
    required this.banksChanged,
    required this.questionsChanged,
    required this.statsChanged,
    required this.bytesUploaded,
    this.warnings = const [],
    this.pushed = true,
    this.incremental = false,
    this.rowsSent = 0,
    this.rowsTotal = 0,
  });

  final DateTime at;
  final int peersMerged;
  final int peersSkipped;
  final int banksChanged;
  final int questionsChanged;
  final int statsChanged;
  final int bytesUploaded;
  final List<String> warnings;

  /// 本次是否真的写了包（数据没变且没有新的对端确认要回传时会跳过）。
  final bool pushed;
  final bool incremental;
  final int rowsSent;
  final int rowsTotal;

  int get changedRows => banksChanged + questionsChanged + statsChanged;
}

/// 一次刷题同步口令轮换的结果（供页面提示与测试用）。
class PracticePassphraseRotationResult {
  const PracticePassphraseRotationResult({
    required this.at,
    required this.packagesRead,
    required this.peersMerged,
    required this.banksChanged,
    required this.questionsChanged,
    required this.statsChanged,
    required this.bytesUploaded,
  });

  final DateTime at;
  final int packagesRead;
  final int peersMerged;
  final int banksChanged;
  final int questionsChanged;
  final int statsChanged;
  final int bytesUploaded;
}

typedef PracticeSyncProviderFactory = Future<SyncProvider> Function(
  PracticeSyncSettings settings,
);

/// 独立刷题同步：自己的包、自己的口令、自己的云端配置。
///
/// v3 协议：
/// - 每台设备用单调 `seq` 标识自己发出的包；`seen` 在信封里回传各对端已合并的 seq；
/// - `baseline` 是所有已知对端都确认过的包快照指纹，下一包只发相对 baseline 变化的行；
/// - 已经合并过的包序号存 `peerHistory`，用来校验增量包 `base_seq`；
/// - 行按 `updated_at` LWW，删除用墓碑；同时间用内容确定性裁决；
/// - 题目只同步纯文本：题目 payload 里的 `images` 在发送前移除，合并时保留
///   本机已有图片，不接收对端图片；可选同步每题作答进度（`stats`）；
/// - 口令轮换先合并并删除所有旧口令刷题包，再用新口令写入本机全量包。
class PracticeSyncService {
  PracticeSyncService(
    this._db,
    this._settings, {
    PracticeSyncProviderFactory? providerFactory,
  }) : _providerFactory = providerFactory ?? practiceProviderFor;

  final PracticeDatabase _db;
  final PracticeSyncSettingsRepository _settings;
  final PracticeSyncProviderFactory _providerFactory;

  static const int _packageSchemaVersion = 3;

  Future<void> _tail = Future<void>.value();

  /// 同一设备上的自动同步与手动同步共用本实例：串行执行，避免并发分配同一个 seq。
  /// 两台不同设备是不同的服务实例/进程，仍可同时同步。
  Future<PracticeSyncReport> syncNow({required String passphrase}) =>
      _serialize(() => _syncNow(passphrase: passphrase));

  Future<T> _serialize<T>(Future<T> Function() action) async {
    final previous = _tail;
    final gate = Completer<void>();
    _tail = gate.future;
    await previous;
    try {
      return await action();
    } finally {
      gate.complete();
    }
  }

  Future<PracticeSyncReport> _syncNow({required String passphrase}) async {
    final secret = passphrase.trim();
    if (secret.length < 6) {
      throw ArgumentError('刷题同步口令至少 6 位');
    }
    await _settings.ensureDeviceId();
    final settings = await _settings.loadForSync();
    final provider = await _providerFactory(settings);
    if (!await provider.isReady()) {
      throw const SyncIoException('刷题同步配置不可用：请检查介质、账号/Token、仓库或目录');
    }

    final ownId = settings.deviceId;
    var state = await _readState();
    final incoming = await provider.readAll();
    final ownPackagePresent = incoming.any(
      (pkg) =>
          pkg.info.deviceId == ownId && pkg.info.scope == syncScopePractice,
    );
    final peers = <SyncStoredPackage>[];
    var ignoredNonPractice = 0;
    for (final pkg in incoming) {
      if (pkg.info.deviceId == ownId) continue;
      if (pkg.info.scope != syncScopePractice) {
        ignoredNonPractice++;
        continue;
      }
      peers.add(pkg);
    }
    // 旧→新处理：同一对端若有多个历史包，先让基线包进入 history。
    peers.sort((a, b) => a.info.exportedAt.compareTo(b.info.exportedAt));

    final warnings = <String>[];
    var peersMerged = 0;
    var peersSkipped = 0;
    var handled = 0;
    var hardFailures = 0;
    var missingBase = 0;
    var banksChanged = 0;
    var questionsChanged = 0;
    var statsChanged = 0;
    SyncPassphraseException? passphraseError;
    SyncFormatException? formatError;
    SyncIoException? ioError;
    Object? otherError;

    for (final pkg in peers) {
      final name = pkg.info.deviceName.trim().isEmpty
          ? '对端设备'
          : pkg.info.deviceName;
      try {
        final envelope = decodeSyncEnvelope(pkg.text);
        if (envelope.scope != syncScopePractice) {
          throw const SyncFormatException('不是刷题同步包');
        }
        final peerId = envelope.deviceId;
        if (peerId.isEmpty || peerId == ownId) continue;
        final clear = await openSyncPayload(
          passphrase: secret,
          envelope: envelope,
        );
        final Object? decoded;
        try {
          decoded = jsonDecode(utf8.decode(clear));
        } on FormatException {
          throw const SyncFormatException('刷题同步包内容不是合法 JSON');
        }
        if (decoded is! Map) {
          throw const SyncFormatException('刷题同步包内容不是 JSON 对象');
        }
        final package = Map<String, dynamic>.from(decoded);
        _validatePracticeFormat(package);
        final peerSeq = _requirePositiveInt(package, 'seq');
        final ackSeq = envelope.seen[ownId];

        // 同一个对端包的 seq 已经完整合并过：不重复合并，但仍处理新确认。
        if (state.knowsPeerPackage(peerId, peerSeq)) {
          state = state.withPeerAck(peerId, ackSeq);
          handled++;
          continue;
        }

        final incremental = package['incremental'] == true;
        if (incremental) {
          final baseSeq = _requirePositiveInt(package, 'base_seq');
          if (!state.knowsPeerPackage(peerId, baseSeq)) {
            missingBase++;
            peersSkipped++;
            state = state.withPeerAck(peerId, ackSeq);
            warnings.add('$name 的刷题增量包缺少本机已合并的基线，已跳过；下次推送会回退全量');
            continue;
          }
        }

        final counts = await _mergePackage(
          package,
          includeProgress: settings.syncProgress,
        );
        state = state
            .withMergedPeerPackage(peerId, peerSeq)
            .withPeerAck(peerId, ackSeq);
        peersMerged++;
        handled++;
        banksChanged += counts.banks;
        questionsChanged += counts.questions;
        statsChanged += counts.stats;
      } on SyncPassphraseException catch (e) {
        passphraseError ??= e;
        hardFailures++;
        peersSkipped++;
        warnings.add('$name 的刷题包解不开（口令不一致或包被改过），已跳过');
      } on SyncFormatException catch (e) {
        formatError ??= e;
        hardFailures++;
        peersSkipped++;
        warnings.add('$name 的刷题包格式不对：${e.message}，已跳过');
      } on SyncIoException catch (e) {
        ioError ??= e;
        hardFailures++;
        peersSkipped++;
        warnings.add('$name 的刷题包读取失败：${e.message}，已跳过');
      } on Object catch (e) {
        otherError ??= e;
        hardFailures++;
        peersSkipped++;
        warnings.add('$name 的刷题包合并失败，已跳过');
      }
    }

    if (peers.isNotEmpty && handled == 0 && missingBase == 0) {
      if (passphraseError != null) throw passphraseError;
      if (formatError != null) throw formatError;
      if (ioError != null) throw ioError;
      if (otherError != null) throw otherError;
      throw const SyncIoException('没有可合并的刷题同步包');
    }
    if (ignoredNonPractice > 0) {
      warnings.add('已忽略 $ignoredNonPractice 个非刷题同步包');
    }

    // 先按已收到的确认尝试晋升基线，再决定本次是增量还是全量。
    state = state.promoteIfAcked();
    await _saveState(state);

    final now = DateTime.now().toUtc();
    final rawPackage = await _buildRawPackage(settings, now: now);
    final currentFingerprints = practiceFingerprintsOfPackage(rawPackage);
    final seen = state.seenByPeer;
    final forceFull = missingBase > 0 || hardFailures > 0 || !ownPackagePresent;
    final needsPush =
        forceFull ||
        state.pendingSeq == null ||
        state.pending == null ||
        !_stringMapEquals(state.pending!, currentFingerprints) ||
        !_intMapEquals(state.lastPushSeen, seen);

    if (!needsPush) {
      await _settings.markSynced(
        now,
        peerName: peers.isEmpty ? null : peers.first.info.deviceName,
      );
      return PracticeSyncReport(
        at: now,
        peersMerged: peersMerged,
        peersSkipped: peersSkipped,
        banksChanged: banksChanged,
        questionsChanged: questionsChanged,
        statsChanged: statsChanged,
        bytesUploaded: 0,
        warnings: List.unmodifiable(warnings),
        pushed: false,
        rowsTotal: _totalRowCount(rawPackage),
      );
    }

    final nextSeq = state.localSeq + 1;
    final useIncremental =
        settings.incremental &&
        !forceFull &&
        state.hasBaseline &&
        state.baseUsableByAllPeers;
    var outgoing = useIncremental
        ? diffPracticePackage(
            rawPackage,
            state.baseline!,
            baseSeq: state.baselineSeq!,
          )
        : Map<String, dynamic>.from(rawPackage);
    outgoing['seq'] = nextSeq;
    outgoing['incremental'] = useIncremental;
    if (useIncremental) {
      outgoing['base_seq'] = state.baselineSeq;
    } else {
      outgoing.remove('base_seq');
    }

    final rowsSent = _totalRowCount(outgoing);
    final rowCounts = _packageHeaderRowCounts(
      outgoing,
      incremental: useIncremental,
    );
    final payload = utf8.encode(jsonEncode(outgoing));
    final envelope = await sealSyncPayload(
      passphrase: secret,
      payload: payload,
      deviceId: ownId,
      deviceName: settings.deviceName,
      exportedAt: now,
      rowCounts: rowCounts,
      schemaVersion: _packageSchemaVersion,
      scope: syncScopePractice,
      seen: seen,
    );
    final text = encodeSyncEnvelope(envelope);

    // 先持久化序号分配，再写远端：写成功后进程死亡也不会在下次复用同一个 seq。
    final allocated = state.copyWith(localSeq: nextSeq);
    await _saveState(allocated);
    await provider.writeLocal(ownId, text);
    await _saveState(allocated.withOwnPush(nextSeq, currentFingerprints, seen));
    await _settings.markSynced(
      now,
      peerName: peers.isEmpty ? null : peers.first.info.deviceName,
    );
    return PracticeSyncReport(
      at: now,
      peersMerged: peersMerged,
      peersSkipped: peersSkipped,
      banksChanged: banksChanged,
      questionsChanged: questionsChanged,
      statsChanged: statsChanged,
      bytesUploaded: utf8.encode(text).length,
      warnings: List.unmodifiable(warnings),
      pushed: true,
      incremental: useIncremental,
      rowsSent: rowsSent,
      rowsTotal: _totalRowCount(rawPackage),
    );
  }

  /// 口径变化（例如重新打开进度同步）后清空对端包历史，下一次同步按新口径
  /// 重新合并对端现有包，并重新发一份全量包；本机包序号继续单调递增。
  Future<void> resetPeerMergeHistory() => _serialize(() async {
    final state = await _readState();
    await _saveState(PracticeSyncState(localSeq: state.localSeq));
  });

  /// 轮换刷题同步口令。
  ///
  /// 用旧口令解开全部现有刷题包并合并到本机后，删除这些旧包（含本机旧包），
  /// 再用新口令写入一份本机全量包。这样远端不会留下旧口令可解的刷题包；
  /// 其他设备必须改用新口令后才能读出本机新包。
  Future<PracticePassphraseRotationResult> rotatePassphrase({
    required String oldPassphrase,
    required String newPassphrase,
  }) => _serialize(
    () => _rotatePassphrase(
      oldPassphrase: oldPassphrase,
      newPassphrase: newPassphrase,
    ),
  );

  Future<PracticePassphraseRotationResult> _rotatePassphrase({
    required String oldPassphrase,
    required String newPassphrase,
  }) async {
    final oldSecret = oldPassphrase.trim();
    final newSecret = newPassphrase.trim();
    if (oldSecret.length < 6) {
      throw ArgumentError('刷题同步口令至少 6 位');
    }
    if (newSecret.length < 6) {
      throw ArgumentError('新刷题同步口令至少 6 位');
    }
    if (oldSecret == newSecret) {
      throw ArgumentError('新口令不能和旧口令一样');
    }
    await _settings.ensureDeviceId();
    final settings = await _settings.loadForSync();
    final provider = await _providerFactory(settings);
    if (!await provider.isReady()) {
      throw const SyncIoException('刷题同步配置不可用：请检查介质、账号/Token、仓库或目录');
    }
    final SyncPackageDeleter? deleter = provider is SyncPackageDeleter
        ? provider as SyncPackageDeleter
        : null;
    if (deleter == null) {
      throw const SyncIoException('当前同步介质不支持刷题口令轮换');
    }

    final ownId = settings.deviceId;
    final incoming = await provider.readAll();
    final practice =
        <({SyncEnvelope envelope, Map<String, dynamic> package})>[];
    for (final stored in incoming) {
      if (stored.info.scope != syncScopePractice) continue;
      final envelope = decodeSyncEnvelope(stored.text);
      if (envelope.scope != syncScopePractice) continue;
      final Uint8List clear;
      try {
        clear = await openSyncPayload(
          passphrase: oldSecret,
          envelope: envelope,
        );
      } on SyncPassphraseException {
        throw const SyncPassphraseException('旧口令验证失败（解不开现有刷题同步包）');
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(clear));
      } on FormatException {
        throw const SyncFormatException('刷题同步包内容不是合法 JSON，无法轮换');
      }
      if (decoded is! Map) {
        throw const SyncFormatException('刷题同步包内容不是 JSON 对象，无法轮换');
      }
      final package = Map<String, dynamic>.from(decoded);
      try {
        _validatePracticeFormat(package);
        _requirePositiveInt(package, 'seq');
      } on SyncFormatException catch (e) {
        throw SyncFormatException('现有刷题包无法用于口令轮换：${e.message}');
      }
      practice.add((envelope: envelope, package: package));
    }

    // 没有远端包时没有可验证的旧密文；若自动同步存了口令，至少核对一次。
    if (practice.isEmpty && settings.autoSync) {
      final stored = await _settings.readStoredPassphrase();
      if (stored != null &&
          stored.trim().isNotEmpty &&
          stored.trim() != oldSecret) {
        throw const SyncPassphraseException('旧口令验证失败（与已保存的同步口令不一致）');
      }
    }

    // 先合并且确认全部旧包可读，再进行任何远端写入；失败时远端保持原样。
    var state = await _readState();
    var maxLocalSeq = state.localSeq;
    var peersMerged = 0;
    var banksChanged = 0;
    var questionsChanged = 0;
    var statsChanged = 0;
    for (final item in practice) {
      final seq = _requirePositiveInt(item.package, 'seq');
      if (item.envelope.deviceId == ownId && seq > maxLocalSeq) {
        maxLocalSeq = seq;
      }
      final counts = await _mergePackage(
        item.package,
        includeProgress: settings.syncProgress,
      );
      banksChanged += counts.banks;
      questionsChanged += counts.questions;
      statsChanged += counts.stats;
      if (item.envelope.deviceId != ownId) peersMerged++;
    }

    // 删除全部旧口令的刷题包（包括本机旧包），随后写入新口令的本机全量包。
    final ids = <String>{for (final item in practice) item.envelope.deviceId};
    for (final id in ids) {
      await deleter.deletePackage(id);
    }

    final now = DateTime.now().toUtc();
    final rawPackage = await _buildRawPackage(settings, now: now);
    final fingerprints = practiceFingerprintsOfPackage(rawPackage);
    final nextSeq = maxLocalSeq + 1;
    final outgoing = Map<String, dynamic>.from(rawPackage);
    outgoing['seq'] = nextSeq;
    outgoing['incremental'] = false;
    outgoing.remove('base_seq');
    final rowCounts = _packageHeaderRowCounts(outgoing, incremental: false);
    final envelope = await sealSyncPayload(
      passphrase: newSecret,
      payload: utf8.encode(jsonEncode(outgoing)),
      deviceId: ownId,
      deviceName: settings.deviceName,
      exportedAt: now,
      rowCounts: rowCounts,
      schemaVersion: _packageSchemaVersion,
      scope: syncScopePractice,
      seen: const {},
    );
    final text = encodeSyncEnvelope(envelope);

    // 先持久化序号分配，再写远端：写成功后进程死亡也不会在下次复用同一个 seq。
    final allocated = PracticeSyncState(localSeq: nextSeq);
    await _saveState(allocated);
    await provider.writeLocal(ownId, text);
    await _saveState(allocated.withOwnPush(nextSeq, fingerprints, const {}));
    await _settings.markSynced(now);
    if (settings.autoSync) {
      await _settings.saveAutoSync(true, passphrase: newSecret);
    }
    return PracticePassphraseRotationResult(
      at: now,
      packagesRead: practice.length,
      peersMerged: peersMerged,
      banksChanged: banksChanged,
      questionsChanged: questionsChanged,
      statsChanged: statsChanged,
      bytesUploaded: utf8.encode(text).length,
    );
  }

  Future<PracticeSyncState> _readState() async {
    final rows = await _db
        .customSelect(
          'SELECT value FROM practice_meta_rows WHERE key = ?',
          variables: [Variable.withString(practiceSyncStateKey)],
        )
        .get();
    if (rows.isEmpty) return PracticeSyncState.empty;
    return PracticeSyncState.tryDecode(rows.single.read<String>('value'));
  }

  Future<void> _saveState(PracticeSyncState state) async {
    await _db
        .into(_db.practiceMetaRows)
        .insertOnConflictUpdate(
          PracticeMetaRowsCompanion.insert(
            key: practiceSyncStateKey,
            value: state.encode(),
          ),
        );
  }

  Future<Map<String, dynamic>> _buildRawPackage(
    PracticeSyncSettings settings, {
    required DateTime now,
  }) async {
    final banks = await _db.select(_db.practiceBankRows).get();
    final questions = await _db.select(_db.practiceQuestionRows).get();
    final stats = await _db.select(_db.practiceStatRows).get();
    return <String, dynamic>{
      'format': practiceFormat,
      'format_version': practiceFormatVersion,
      'schema_version': _packageSchemaVersion,
      'exported_at': now.toUtc().toIso8601String(),
      'device_id': settings.deviceId,
      'device_name': settings.deviceName,
      'banks': [
        for (final row in banks)
          <String, dynamic>{
            'id': row.id,
            'title': row.title,
            'source': row.source,
            'ord': row.ord,
            'created_at': row.createdAt,
            'updated_at': row.updatedAt,
            'deleted_at': row.deletedAt,
          },
      ],
      'questions': [
        for (final row in questions)
          <String, dynamic>{
            'bank_id': row.bankId,
            'id': row.id,
            'ord': row.ord,
            'payload': _stripQuestionMedia(
              row.payloadJson,
              what: '本机题目 payload',
            ),
            'updated_at': row.updatedAt,
            'deleted_at': row.deletedAt,
          },
      ],
      'stats': [
        if (settings.syncProgress)
          for (final row in stats)
            <String, dynamic>{
              'bank_id': row.bankId,
              'question_id': row.questionId,
              'payload': row.payloadJson,
              'updated_at': row.updatedAt,
              'deleted_at': row.deletedAt,
            },
      ],
    };
  }

  /// 题目同步只发送纯文本：发送前从 payload 中移除图片/媒体键。
  String _stripQuestionMedia(String payloadJson, {required String what}) {
    final payload = _decodeJsonObject(payloadJson, what);
    var changed = false;
    for (final key in const ['images', 'image']) {
      if (payload.containsKey(key)) {
        payload.remove(key);
        changed = true;
      }
    }
    return changed ? jsonEncode(payload) : payloadJson;
  }

  String? _tryStripQuestionMedia(String payloadJson) {
    try {
      return _stripQuestionMedia(payloadJson, what: '本机题目 payload');
    } on SyncFormatException {
      return null;
    }
  }

  /// 合并远端纯文本题目时保留本机已有图片；新题目不带任何图片。
  ///
  /// 统一按 [PracticeQuestion.toJson] 的字段顺序落库（`images` 恒在末尾），
  /// 这样本地只改统计时 [DriftPracticeStore] 不会因为 JSON 文本差异误把题目
  /// 重写/抬高 updated_at，避免增量包被无关题目撑大。
  String _preserveLocalQuestionImages(
    String remoteText,
    String? localPayloadJson,
  ) {
    var images = const <String>[];
    if (localPayloadJson != null) {
      try {
        final local = _decodeJsonObject(localPayloadJson, '本机题目 payload');
        final raw = local['images'];
        if (raw is List) images = [for (final item in raw) '$item'];
      } on SyncFormatException {
        // 本机旧数据损坏时仍按纯文本导入，不因图片字段阻止同步。
      }
    }
    final Map<String, dynamic> remote;
    try {
      remote = _decodeJsonObject(remoteText, '题目 payload');
    } on SyncFormatException {
      rethrow;
    }
    try {
      final question = PracticeQuestion.fromJson(remote);
      return jsonEncode(question.copyWith(images: images).toJson());
    } on FormatException catch (e) {
      throw SyncFormatException('题目 payload 不合法：${e.message}');
    }
  }

  Map<String, dynamic> _decodeJsonObject(String raw, String what) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw SyncFormatException('$what 不是合法 JSON');
    }
    if (decoded is! Map) {
      throw SyncFormatException('$what 不是 JSON 对象');
    }
    return Map<String, dynamic>.from(decoded);
  }

  void _validatePracticeFormat(Map<String, dynamic> package) {
    if (package['format'] != practiceFormat) {
      throw const SyncFormatException('不是刷题同步包');
    }
    final version = package['format_version'];
    if (version is! int) {
      throw const SyncFormatException('刷题同步包缺少格式版本');
    }
    if (version > practiceFormatVersion) {
      throw const SyncFormatException('刷题同步包来自更新的版本，请先升级本机 App');
    }
    if (version < practiceFormatVersion) {
      throw const SyncFormatException('刷题同步包版本过旧，请两台设备都升级到最新版后重新同步');
    }
  }

  int _requirePositiveInt(Map<String, dynamic> package, String key) {
    final value = package[key];
    if (value is num && value.toInt() > 0) return value.toInt();
    throw SyncFormatException('刷题同步包字段 $key 缺失或不合法');
  }

  Future<({int banks, int questions, int stats})> _mergePackage(
    Map<String, dynamic> package, {
    required bool includeProgress,
  }) async {
    final banks = _rowList(package['banks'], 'banks');
    final questions = _rowList(package['questions'], 'questions');
    final stats = includeProgress
        ? _rowList(package['stats'], 'stats')
        : const <Map<String, dynamic>>[];
    var banksChanged = 0;
    var questionsChanged = 0;
    var statsChanged = 0;

    await _db.transaction(() async {
      final oldBanks = await _db.select(_db.practiceBankRows).get();
      final bankById = {for (final row in oldBanks) row.id: row};
      for (final row in banks) {
        final id = _reqString(row, 'id');
        final title = _reqString(row, 'title');
        final source = _optString(row, 'source');
        final ord = _optInt(row, 'ord') ?? 0;
        final createdAt = _reqInt(row, 'created_at');
        final updatedAt = _reqInt(row, 'updated_at');
        final deletedAt = _optInt(row, 'deleted_at');
        final old = bankById[id];
        if (old != null) {
          final same =
              updatedAt == old.updatedAt &&
              old.title == title &&
              old.source == source &&
              old.ord == ord &&
              old.createdAt == createdAt &&
              old.deletedAt == deletedAt;
          if (same) continue;
          if (updatedAt < old.updatedAt) continue;
          if (updatedAt == old.updatedAt) {
            final localKey = jsonEncode([
              old.title,
              old.source,
              old.ord,
              old.createdAt,
              old.deletedAt,
            ]);
            final remoteKey = jsonEncode([
              title,
              source,
              ord,
              createdAt,
              deletedAt,
            ]);
            if (remoteKey.compareTo(localKey) < 0) continue;
          }
        }
        await _db
            .into(_db.practiceBankRows)
            .insertOnConflictUpdate(
              PracticeBankRowsCompanion(
                id: Value(id),
                title: Value(title),
                source: Value(source),
                ord: Value(ord),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                deletedAt: Value<int?>(deletedAt),
              ),
            );
        banksChanged++;
      }

      final oldQuestions = await _db.select(_db.practiceQuestionRows).get();
      final questionByKey = {
        for (final row in oldQuestions) _rowKey(row.bankId, row.id): row,
      };
      for (final row in questions) {
        final bankId = _reqString(row, 'bank_id');
        final id = _reqString(row, 'id');
        final ord = _optInt(row, 'ord') ?? 0;
        final payload = _stripQuestionMedia(
          _reqJsonObjectString(row, 'payload'),
          what: '题目 payload',
        );
        final updatedAt = _reqInt(row, 'updated_at');
        final deletedAt = _optInt(row, 'deleted_at');
        final old = questionByKey[_rowKey(bankId, id)];
        final oldPayload = old == null
            ? null
            : (_tryStripQuestionMedia(old.payloadJson) ?? old.payloadJson);
        if (old != null) {
          final same =
              updatedAt == old.updatedAt &&
              old.ord == ord &&
              oldPayload == payload &&
              old.deletedAt == deletedAt;
          if (same) continue;
          if (updatedAt < old.updatedAt) continue;
          if (updatedAt == old.updatedAt) {
            final localKey = jsonEncode([old.ord, oldPayload, old.deletedAt]);
            final remoteKey = jsonEncode([ord, payload, deletedAt]);
            if (remoteKey.compareTo(localKey) < 0) continue;
          }
        }
        final writePayload = _preserveLocalQuestionImages(
          payload,
          old?.payloadJson,
        );
        await _db
            .into(_db.practiceQuestionRows)
            .insertOnConflictUpdate(
              PracticeQuestionRowsCompanion(
                bankId: Value(bankId),
                id: Value(id),
                ord: Value(ord),
                payloadJson: Value(writePayload),
                updatedAt: Value(updatedAt),
                deletedAt: Value<int?>(deletedAt),
              ),
            );
        questionsChanged++;
      }

      final oldStats = await _db.select(_db.practiceStatRows).get();
      final statByKey = {
        for (final row in oldStats) _rowKey(row.bankId, row.questionId): row,
      };
      for (final row in stats) {
        final bankId = _reqString(row, 'bank_id');
        final questionId = _reqString(row, 'question_id');
        final payload = _reqJsonObjectString(row, 'payload');
        final updatedAt = _reqInt(row, 'updated_at');
        final deletedAt = _optInt(row, 'deleted_at');
        final old = statByKey[_rowKey(bankId, questionId)];
        if (old != null) {
          final same =
              updatedAt == old.updatedAt &&
              old.payloadJson == payload &&
              old.deletedAt == deletedAt;
          if (same) continue;
          if (updatedAt < old.updatedAt) continue;
          if (updatedAt == old.updatedAt) {
            final localKey = jsonEncode([old.payloadJson, old.deletedAt]);
            final remoteKey = jsonEncode([payload, deletedAt]);
            if (remoteKey.compareTo(localKey) < 0) continue;
          }
        }
        await _db
            .into(_db.practiceStatRows)
            .insertOnConflictUpdate(
              PracticeStatRowsCompanion(
                bankId: Value(bankId),
                questionId: Value(questionId),
                payloadJson: Value(payload),
                updatedAt: Value(updatedAt),
                deletedAt: Value<int?>(deletedAt),
              ),
            );
        statsChanged++;
      }
    });
    return (
      banks: banksChanged,
      questions: questionsChanged,
      stats: statsChanged,
    );
  }

  Map<String, int> _packageHeaderRowCounts(
    Map<String, dynamic> package, {
    required bool incremental,
  }) {
    int activeCount(String key) {
      final rows = _rows(package[key]);
      var count = 0;
      for (final row in rows) {
        if (row['deleted_at'] == null) count++;
      }
      return count;
    }

    return {
      'banks': activeCount('banks'),
      'questions': activeCount('questions'),
      'stats': activeCount('stats'),
      if (incremental) 'incremental': 1,
    };
  }

  int _totalRowCount(Map<String, dynamic> package) =>
      _rows(package['banks']).length +
      _rows(package['questions']).length +
      _rows(package['stats']).length;

  List<Map<String, dynamic>> _rowList(Object? raw, String name) {
    if (raw == null) return const [];
    if (raw is! List) {
      throw SyncFormatException('刷题同步包的 $name 不是数组');
    }
    final rows = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) {
        throw SyncFormatException('刷题同步包的 $name 含非法行');
      }
      rows.add(Map<String, dynamic>.from(item));
    }
    return rows;
  }

  List<Map<String, dynamic>> _rows(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  String _reqString(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is! String || value.trim().isEmpty) {
      throw SyncFormatException('刷题同步包缺少字段 $key');
    }
    return value;
  }

  String _optString(Map<String, dynamic> row, String key) {
    final value = row[key];
    return value is String ? value : '';
  }

  int _reqInt(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is num) return value.toInt();
    throw SyncFormatException('刷题同步包字段 $key 缺失或类型不对');
  }

  int? _optInt(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is num) return value.toInt();
    throw SyncFormatException('刷题同步包字段 $key 类型不对');
  }

  String _reqJsonObjectString(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is! String) {
      throw SyncFormatException('刷题同步包字段 $key 不是字符串');
    }
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map) {
        throw SyncFormatException('刷题同步包字段 $key 不是 JSON 对象');
      }
    } on FormatException {
      throw SyncFormatException('刷题同步包字段 $key 不是合法 JSON');
    }
    return value;
  }

  bool _stringMapEquals(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool _intMapEquals(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  String _rowKey(String a, String b) => '$a\u0000$b';
}
