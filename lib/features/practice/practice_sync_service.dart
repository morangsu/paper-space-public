import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../sync/sync_crypto.dart';
import '../sync/sync_models.dart';
import '../sync/sync_provider.dart';
import 'practice_database.dart';
import 'practice_sync_assets.dart';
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
    this.assetsUploaded = 0,
    this.assetsDownloaded = 0,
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
  final int assetsUploaded;
  final int assetsDownloaded;

  int get changedRows => banksChanged + questionsChanged + statsChanged;
}

typedef PracticeSyncProviderFactory = Future<SyncProvider> Function(
  PracticeSyncSettings settings,
);

/// 独立刷题同步：自己的包、自己的口令、自己的云端配置。
///
/// v2 协议：
/// - 每台设备用单调 `seq` 标识自己发出的包；`seen` 在信封里回传各对端已合并的 seq；
/// - `baseline` 是所有已知对端都确认过的包快照指纹，下一包只发相对 baseline 变化的行；
/// - 已经合并过的包序号存 `peerHistory`，用来校验增量包 `base_seq`；
/// - 行按 `updated_at` LWW，删除用墓碑；同时间用内容确定性裁决；
/// - 大图片拆成独立的加密资产文件（`PracticeAssetCipher` + `SyncAssetProvider`），
///   主包只留 `asset://<sha>` 引用；小图仍内嵌。
class PracticeSyncService {
  PracticeSyncService(
    this._db,
    this._settings, {
    PracticeSyncProviderFactory? providerFactory,
  }) : _providerFactory = providerFactory ?? practiceProviderFor;

  final PracticeDatabase _db;
  final PracticeSyncSettingsRepository _settings;
  final PracticeSyncProviderFactory _providerFactory;

  static const int _packageSchemaVersion = 2;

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
    final settings = await _settings.load();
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
    var assetsDownloaded = 0;
    SyncPassphraseException? passphraseError;
    SyncFormatException? formatError;
    SyncIoException? ioError;
    Object? otherError;

    final cipher = PracticeAssetCipher(secret);
    final oldPayloads = await _questionPayloadMap();
    final resolvedImages = <String, String>{};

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

        final resolved = await _resolveIncomingQuestionAssets(
          package,
          provider: provider,
          cipher: cipher,
          oldPayloads: oldPayloads,
          cache: resolvedImages,
        );
        assetsDownloaded += resolved.downloaded;
        final counts = await _mergePackage(resolved.package);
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
        assetsDownloaded: assetsDownloaded,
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

    final prepared = await _prepareOutgoingQuestionAssets(
      outgoing,
      provider: provider,
      cipher: cipher,
    );
    outgoing = prepared.package;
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
      assetsUploaded: prepared.uploaded,
      assetsDownloaded: assetsDownloaded,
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

  Future<Map<String, String>> _questionPayloadMap() async {
    final rows = await _db.select(_db.practiceQuestionRows).get();
    return {
      for (final row in rows) _rowKey(row.bankId, row.id): row.payloadJson,
    };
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
            'payload': row.payloadJson,
            'updated_at': row.updatedAt,
            'deleted_at': row.deletedAt,
          },
      ],
      'stats': [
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

  /// 大图转成独立资产：主包只留引用；返回上传数量和转换后的包。
  Future<({Map<String, dynamic> package, int uploaded})>
  _prepareOutgoingQuestionAssets(
    Map<String, dynamic> package, {
    required SyncProvider provider,
    required PracticeAssetCipher cipher,
  }) async {
    final rows = _rows(package['questions']);
    final SyncAssetProvider? assetProvider = provider is SyncAssetProvider
        ? provider as SyncAssetProvider
        : null;
    if (rows.isEmpty || assetProvider == null) {
      return (package: package, uploaded: 0);
    }
    final assets = <String, Uint8List>{};
    final outRows = <Map<String, dynamic>>[];
    for (final row in rows) {
      final outRow = Map<String, dynamic>.from(row);
      final payloadRaw = outRow['payload'];
      if (payloadRaw is String) {
        Map<String, dynamic>? payload;
        try {
          payload = _decodeJsonObject(payloadRaw, '题目 payload');
        } on SyncFormatException {
          payload = null;
        }
        final imagesRaw = payload?['images'];
        if (payload != null && imagesRaw is List) {
          var changed = false;
          final imagesOut = <String>[];
          for (final imageRaw in imagesRaw) {
            if (imageRaw is! String) {
              imagesOut.add('$imageRaw');
              continue;
            }
            if (imageRaw.startsWith(practiceAssetRefPrefix)) {
              imagesOut.add(imageRaw);
              continue;
            }
            final image = parsePracticeImage(imageRaw);
            if (image == null ||
                image.bytes.length < practiceAssetOffloadThreshold) {
              imagesOut.add(imageRaw);
              continue;
            }
            final blob = encodePracticeAssetBlob(image);
            final sha = practiceAssetSha(blob);
            final name = practiceAssetNameFromSha(sha);
            assets.putIfAbsent(name, () => blob);
            imagesOut.add(practiceAssetRefFromSha(sha));
            changed = true;
          }
          if (changed) {
            payload['images'] = imagesOut;
            outRow['payload'] = jsonEncode(payload);
          }
        }
      }
      outRows.add(outRow);
    }
    var uploaded = 0;
    for (final entry in assets.entries) {
      // 内容寻址资产可能已由本机/对端上传过：探测存在就跳过，避免大图重复上传。
      if (await assetProvider.hasAsset(entry.key)) continue;
      await assetProvider.writeAsset(
        entry.key,
        await cipher.encrypt(entry.value),
      );
      uploaded++;
    }
    final result = Map<String, dynamic>.from(package);
    result['questions'] = outRows;
    return (package: result, uploaded: uploaded);
  }

  /// 接收端：把题目里的 `asset://<sha>` 还原回 data URL；
  /// 同一题旧版本已含的相同图片不重新下载。
  Future<({Map<String, dynamic> package, int downloaded})>
  _resolveIncomingQuestionAssets(
    Map<String, dynamic> package, {
    required SyncProvider provider,
    required PracticeAssetCipher cipher,
    required Map<String, String> oldPayloads,
    required Map<String, String> cache,
  }) async {
    final rows = _rows(package['questions']);
    final SyncAssetProvider? assetProvider = provider is SyncAssetProvider
        ? provider as SyncAssetProvider
        : null;
    var downloaded = 0;
    final outRows = <Map<String, dynamic>>[];
    for (final row in rows) {
      final outRow = Map<String, dynamic>.from(row);
      final payloadRaw = outRow['payload'];
      if (payloadRaw is String && payloadRaw.contains(practiceAssetRefPrefix)) {
        final payload = _decodeJsonObject(payloadRaw, '题目 payload');
        final imagesRaw = payload['images'];
        if (imagesRaw is List &&
            imagesRaw.any(
              (img) => img is String && img.startsWith(practiceAssetRefPrefix),
            )) {
          if (assetProvider == null) {
            throw const SyncFormatException('当前同步介质不支持刷题图片资产读取');
          }
          final bankId = _optString(row, 'bank_id');
          final questionId = _optString(row, 'id');
          final localMatches = <String, String>{};
          final oldPayload = oldPayloads[_rowKey(bankId, questionId)];
          if (oldPayload != null) {
            try {
              final old = _decodeJsonObject(oldPayload, '本机题目 payload');
              final oldImages = old['images'];
              if (oldImages is List) {
                for (final oldImage in oldImages) {
                  if (oldImage is! String) continue;
                  final parsed = parsePracticeImage(oldImage);
                  if (parsed == null) continue;
                  final sha = practiceAssetSha(encodePracticeAssetBlob(parsed));
                  localMatches[sha] = oldImage;
                }
              }
            } on SyncFormatException {
              // 旧数据损坏不影响从远端取资产。
            }
          }

          final imagesOut = <String>[];
          for (final imageRaw in imagesRaw) {
            if (imageRaw is! String) {
              imagesOut.add('$imageRaw');
              continue;
            }
            final sha = practiceAssetShaFromRef(imageRaw);
            if (sha == null) {
              if (imageRaw.startsWith(practiceAssetRefPrefix)) {
                throw const SyncFormatException('题目图片资产引用不合法');
              }
              imagesOut.add(imageRaw);
              continue;
            }
            var dataUrl = cache[sha] ?? localMatches[sha];
            if (dataUrl == null) {
              final stored = await assetProvider.readAsset(
                practiceAssetNameFromSha(sha),
              );
              if (stored == null) {
                throw SyncFormatException('同步包缺少图片资产 $sha');
              }
              final Uint8List blob;
              try {
                blob = await cipher.decrypt(stored);
              } on SyncFormatException {
                rethrow;
              } on Object {
                throw const SyncFormatException('图片资产解密失败');
              }
              if (practiceAssetSha(blob) != sha) {
                throw const SyncFormatException('图片资产完整性校验失败');
              }
              final image = decodePracticeAssetBlob(blob);
              dataUrl = practiceDataUrl(image);
              downloaded++;
            }
            cache[sha] = dataUrl;
            imagesOut.add(dataUrl);
          }
          payload['images'] = imagesOut;
          outRow['payload'] = jsonEncode(payload);
        }
      }
      outRows.add(outRow);
    }
    final result = Map<String, dynamic>.from(package);
    result['questions'] = outRows;
    return (package: result, downloaded: downloaded);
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
    Map<String, dynamic> package,
  ) async {
    final banks = _rowList(package['banks'], 'banks');
    final questions = _rowList(package['questions'], 'questions');
    final stats = _rowList(package['stats'], 'stats');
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
        final payload = _reqJsonObjectString(row, 'payload');
        final updatedAt = _reqInt(row, 'updated_at');
        final deletedAt = _optInt(row, 'deleted_at');
        final old = questionByKey[_rowKey(bankId, id)];
        if (old != null) {
          final same =
              updatedAt == old.updatedAt &&
              old.ord == ord &&
              old.payloadJson == payload &&
              old.deletedAt == deletedAt;
          if (same) continue;
          if (updatedAt < old.updatedAt) continue;
          if (updatedAt == old.updatedAt) {
            final localKey = jsonEncode([
              old.ord,
              old.payloadJson,
              old.deletedAt,
            ]);
            final remoteKey = jsonEncode([ord, payload, deletedAt]);
            if (remoteKey.compareTo(localKey) < 0) continue;
          }
        }
        await _db
            .into(_db.practiceQuestionRows)
            .insertOnConflictUpdate(
              PracticeQuestionRowsCompanion(
                bankId: Value(bankId),
                id: Value(id),
                ord: Value(ord),
                payloadJson: Value(payload),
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
