import 'dart:convert';

import 'package:drift/drift.dart';

import '../sync/sync_crypto.dart';
import '../sync/sync_models.dart';
import '../sync/sync_provider.dart';
import 'practice_database.dart';
import 'practice_sync_medium.dart';
import 'practice_sync_settings.dart';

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
  });

  final DateTime at;
  final int peersMerged;
  final int peersSkipped;
  final int banksChanged;
  final int questionsChanged;
  final int statsChanged;
  final int bytesUploaded;
  final List<String> warnings;

  int get changedRows => banksChanged + questionsChanged + statsChanged;
}

typedef PracticeSyncProviderFactory = Future<SyncProvider> Function(
  PracticeSyncSettings settings,
);

/// 独立刷题同步：自己的包、自己的口令、自己的云端配置。
///
/// - 只传刷题库/题目/每题统计，不触碰 FSRS、不传未完成练习断点；
/// - 每行按 `updated_at` LWW 合并，删除用 `deleted_at` 墓碑；
/// - 先合并对端包，再把合并后的本机包写回，双设备可循环同步。
class PracticeSyncService {
  PracticeSyncService(
    this._db,
    this._settings, {
    PracticeSyncProviderFactory? providerFactory,
  }) : _providerFactory = providerFactory ?? practiceProviderFor;

  final PracticeDatabase _db;
  final PracticeSyncSettingsRepository _settings;
  final PracticeSyncProviderFactory _providerFactory;

  static const int _packageSchemaVersion = 1;

  Future<PracticeSyncReport> syncNow({required String passphrase}) async {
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

    final all = await provider.readAll();
    final ownId = settings.deviceId;
    final peers = <SyncStoredPackage>[];
    var ignoredNonPractice = 0;
    for (final pkg in all) {
      if (pkg.info.deviceId == ownId) continue;
      if (pkg.info.scope != syncScopePractice) {
        ignoredNonPractice++;
        continue;
      }
      peers.add(pkg);
    }

    final warnings = <String>[];
    var peersMerged = 0;
    var peersSkipped = 0;
    var banksChanged = 0;
    var questionsChanged = 0;
    var statsChanged = 0;
    SyncPassphraseException? passphraseError;
    SyncFormatException? formatError;
    Object? otherError;

    for (final pkg in peers) {
      final name = pkg.info.deviceName.trim().isEmpty
          ? '对端设备'
          : pkg.info.deviceName;
      try {
        final envelope = decodeSyncEnvelope(pkg.text);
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
        final result = await _mergePackage(Map<String, dynamic>.from(decoded));
        peersMerged++;
        banksChanged += result.banks;
        questionsChanged += result.questions;
        statsChanged += result.stats;
      } on SyncPassphraseException catch (e) {
        passphraseError ??= e;
        peersSkipped++;
        warnings.add('$name 的刷题包解不开（口令不一致或包被改过），已跳过');
      } on SyncFormatException catch (e) {
        formatError ??= e;
        peersSkipped++;
        warnings.add('$name 的刷题包格式不对：${e.message}，已跳过');
      } on Object catch (e) {
        otherError ??= e;
        peersSkipped++;
        warnings.add('$name 的刷题包合并失败，已跳过');
      }
    }

    if (peers.isNotEmpty && peersMerged == 0) {
      if (passphraseError != null) throw passphraseError;
      if (formatError != null) throw formatError;
      if (otherError != null) throw otherError;
      throw const SyncIoException('没有可合并的刷题同步包');
    }
    if (ignoredNonPractice > 0) {
      warnings.add('已忽略 $ignoredNonPractice 个非刷题同步包');
    }

    final package = await _buildPackage(settings);
    final payload = utf8.encode(jsonEncode(package));
    final now = DateTime.now().toUtc();
    final envelope = await sealSyncPayload(
      passphrase: secret,
      payload: payload,
      deviceId: ownId,
      deviceName: settings.deviceName,
      exportedAt: now,
      rowCounts: _packageRowCounts(package),
      schemaVersion: _packageSchemaVersion,
      scope: syncScopePractice,
    );
    final text = encodeSyncEnvelope(envelope);
    await provider.writeLocal(ownId, text);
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
    );
  }

  Future<Map<String, dynamic>> _buildPackage(
    PracticeSyncSettings settings,
  ) async {
    final banks = await _db.select(_db.practiceBankRows).get();
    final questions = await _db.select(_db.practiceQuestionRows).get();
    final stats = await _db.select(_db.practiceStatRows).get();
    return <String, dynamic>{
      'format': practiceFormat,
      'format_version': practiceFormatVersion,
      'schema_version': _packageSchemaVersion,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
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

  Map<String, int> _packageRowCounts(Map<String, dynamic> package) {
    int activeCount(String key) {
      final rows = package[key];
      if (rows is! List) return 0;
      var count = 0;
      for (final row in rows) {
        if (row is Map && row['deleted_at'] == null) count++;
      }
      return count;
    }

    return {
      'banks': activeCount('banks'),
      'questions': activeCount('questions'),
      'stats': activeCount('stats'),
    };
  }

  Future<({int banks, int questions, int stats})> _mergePackage(
    Map<String, dynamic> package,
  ) async {
    if (package['format'] != practiceFormat) {
      throw const SyncFormatException('不是刷题同步包');
    }
    final version = package['format_version'];
    if (version is! int || version > practiceFormatVersion) {
      throw const SyncFormatException('刷题同步包来自更新的版本，请先升级本机 App');
    }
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
            // 同时改同一条时做确定性内容比较，避免两台设备互相覆盖、来回抖动。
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

  String _rowKey(String a, String b) => '$a\u0000$b';
}
