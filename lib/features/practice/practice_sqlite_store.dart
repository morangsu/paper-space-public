import 'dart:convert';

import 'package:drift/drift.dart';

import 'practice_ai_answer.dart';
import 'practice_database.dart';
import 'practice_models.dart';
import 'practice_store.dart';

/// 刷题模块的 SQLite 存储（独立 `practice.sqlite`）。
///
/// 对外仍是 [PracticeStore] 的整份读写接口：调用方（仓储层/UI）不需要知道
/// 底层已经按题库、题目、统计分行存储。写入时按差异更新并保留墓碑，
/// 为独立刷题同步包提供逐行 `updatedAt` / `deletedAt`。
class DriftPracticeStore implements PracticeStore {
  DriftPracticeStore(this._db, {PracticeStore? legacyStore})
    : _legacy = legacyStore ?? FilePracticeStore();

  final PracticeDatabase _db;
  final PracticeStore _legacy;

  Future<void>? _migration;

  static const _legacyMarker = 'legacy_json_migrated_v1';
  static const _activeSessionKey = 'active_session';
  static const _activeExamKey = 'active_exam_v1';
  static const _examHistoryKey = 'exam_history_v1';
  static const _aiReasoningKey = 'ai_reasoning_effort';
  static const _aiAnswerCacheKey = 'ai_answer_cache_v1';

  Future<void> _ensureMigrated() {
    final pending = _migration;
    if (pending != null) return pending;
    final future = _migrate();
    _migration = future;
    return future.catchError((Object error, StackTrace stack) {
      if (identical(_migration, future)) _migration = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<void> _migrate() async {
    final meta = await _readMeta();
    if (meta[_legacyMarker] == '1') return;
    // 库里已经有业务行却没有迁移标记：多半是迁移写完后进程退出，
    // 先补标记，绝不能再把旧 JSON 覆盖到新库上。
    if (await _hasBusinessRows()) {
      await _putMeta(_legacyMarker, '1');
      return;
    }
    final legacy = await _legacy.load();
    if (_isEmptyData(legacy)) {
      await _putMeta(_legacyMarker, '1');
      return;
    }
    await _writeData(legacy);
    await _putMeta(_legacyMarker, '1');
  }

  bool _isEmptyData(PracticeData data) =>
      data.banks.isEmpty &&
      data.stats.isEmpty &&
      data.activeSession == null &&
      data.activeExam == null &&
      data.examHistory.isEmpty &&
      data.aiReasoningEffort.isEmpty;

  Future<bool> _hasBusinessRows() async {
    final banks = await _db.select(_db.practiceBankRows).get();
    if (banks.isNotEmpty) return true;
    final questions = await _db.select(_db.practiceQuestionRows).get();
    if (questions.isNotEmpty) return true;
    final stats = await _db.select(_db.practiceStatRows).get();
    return stats.isNotEmpty;
  }

  Future<Map<String, String>> _readMeta() async {
    final rows = await _db.select(_db.practiceMetaRows).get();
    return {for (final row in rows) row.key: row.value};
  }

  Future<void> _putMeta(String key, String value) async {
    await _db
        .into(_db.practiceMetaRows)
        .insertOnConflictUpdate(
          PracticeMetaRowsCompanion.insert(key: key, value: value),
        );
  }

  @override
  Future<PracticeData> load() async {
    await _ensureMigrated();
    return _readData();
  }

  Future<PracticeData> _readData() async {
    try {
      final meta = await _readMeta();
      final bankRows =
          (await _db.select(_db.practiceBankRows).get())
              .where((row) => row.deletedAt == null)
              .toList()
            ..sort((a, b) {
              final byOrd = a.ord.compareTo(b.ord);
              if (byOrd != 0) return byOrd;
              final byCreated = a.createdAt.compareTo(b.createdAt);
              if (byCreated != 0) return byCreated;
              return a.id.compareTo(b.id);
            });
      final activeBankIds = {for (final row in bankRows) row.id};

      final questionRows =
          (await _db.select(_db.practiceQuestionRows).get())
              .where(
                (row) =>
                    row.deletedAt == null && activeBankIds.contains(row.bankId),
              )
              .toList()
            ..sort((a, b) {
              final byBank = a.bankId.compareTo(b.bankId);
              if (byBank != 0) return byBank;
              final byOrd = a.ord.compareTo(b.ord);
              if (byOrd != 0) return byOrd;
              return a.id.compareTo(b.id);
            });
      final questionsByBank = <String, List<PracticeQuestion>>{};
      for (final row in questionRows) {
        final question = PracticeQuestion.fromJson(
          _decodeMap(row.payloadJson, '题目 ${row.bankId}/${row.id}'),
        );
        questionsByBank.putIfAbsent(row.bankId, () => []).add(question);
      }

      final banks = <PracticeBank>[
        for (final row in bankRows)
          PracticeBank(
            id: row.id,
            title: row.title,
            source: row.source,
            createdAt: row.createdAt,
            questions: List.unmodifiable(
              questionsByBank[row.id] ?? const <PracticeQuestion>[],
            ),
          ),
      ];

      final statRows = (await _db.select(_db.practiceStatRows).get()).where(
        (row) => row.deletedAt == null && activeBankIds.contains(row.bankId),
      );
      final stats = <String, PracticeQuestionStats>{};
      for (final row in statRows) {
        stats[statsKey(
          row.bankId,
          row.questionId,
        )] = PracticeQuestionStats.fromJson(
          _decodeMap(row.payloadJson, '统计 ${row.bankId}/${row.questionId}'),
        );
      }

      PracticeActiveSession? active;
      final rawActive = meta[_activeSessionKey] ?? '';
      if (rawActive.isNotEmpty) {
        active = PracticeActiveSession.fromJson(_decodeMap(rawActive, '断点续刷'));
      }

      PracticeExamSession? activeExam;
      final rawActiveExam = meta[_activeExamKey] ?? '';
      if (rawActiveExam.isNotEmpty) {
        try {
          activeExam = PracticeExamSession.fromJson(
            _decodeMap(rawActiveExam, '模拟考断点'),
          );
        } on PracticeStoreException {
          // 模拟考断点是本机辅助数据，损坏时忽略，不阻断题库加载。
        }
      }

      final examHistory = <PracticeExamRecord>[];
      final rawHistory = meta[_examHistoryKey] ?? '';
      if (rawHistory.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawHistory);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is! Map) continue;
              examHistory.add(
                PracticeExamRecord.fromJson(Map<String, dynamic>.from(item)),
              );
              if (examHistory.length >= PracticeData.maxExamHistory) break;
            }
          }
        } on Object {
          // 历史记录损坏时忽略，不影响题库与统计。
        }
      }

      return PracticeData(
        banks: List.unmodifiable(banks),
        stats: Map.unmodifiable(stats),
        aiReasoningEffort: meta[_aiReasoningKey] ?? '',
        activeSession: active,
        activeExam: activeExam,
        examHistory: List.unmodifiable(examHistory),
      );
    } on PracticeStoreException {
      rethrow;
    } on FormatException catch (e) {
      throw PracticeStoreException('刷题数据损坏：${e.message}');
    }
  }

  Map<String, dynamic> _decodeMap(String raw, String what) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw PracticeStoreException('$what 不是 JSON 对象');
      }
      return Map<String, dynamic>.from(decoded);
    } on FormatException catch (e) {
      throw PracticeStoreException('$what 不是合法 JSON：${e.message}');
    }
  }

  @override
  Future<void> save(PracticeData data) async {
    await _ensureMigrated();
    await _writeData(data);
  }

  @override
  Future<Map<String, PracticeAiAnswer>> loadAiAnswers() async {
    await _ensureMigrated();
    final meta = await _readMeta();
    final raw = meta[_aiAnswerCacheKey] ?? '';
    if (raw.isEmpty) return <String, PracticeAiAnswer>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, PracticeAiAnswer>{};
      final out = <String, PracticeAiAnswer>{};
      for (final entry in decoded.entries) {
        if (entry.value is! Map) continue;
        try {
          out['${entry.key}'] = PracticeAiAnswer.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        } on Object {
          // 单条缓存损坏时忽略，不阻断刷题。
        }
      }
      return out;
    } on Object {
      return <String, PracticeAiAnswer>{};
    }
  }

  @override
  Future<void> saveAiAnswers(Map<String, PracticeAiAnswer> answers) async {
    await _ensureMigrated();
    final raw = answers.isEmpty
        ? ''
        : jsonEncode({
            for (final entry in answers.entries)
              entry.key: entry.value.toJson(),
          });
    await _putMeta(_aiAnswerCacheKey, raw);
  }

  Future<void> _writeData(PracticeData data) async {
    await _db.transaction(() async {
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final meta = await _readMeta();

      // ── 刷题库 ────────────────────────────────────────────────────
      final oldBanks = await _db.select(_db.practiceBankRows).get();
      final oldBankById = {for (final row in oldBanks) row.id: row};
      final keptBanks = <String>{};
      for (var i = 0; i < data.banks.length; i++) {
        final bank = data.banks[i];
        keptBanks.add(bank.id);
        final old = oldBankById[bank.id];
        final changed =
            old == null ||
            old.deletedAt != null ||
            old.title != bank.title ||
            old.source != bank.source ||
            old.ord != i ||
            old.createdAt != bank.createdAt;
        if (!changed) continue;
        final stamp = _nextStamp(old?.updatedAt, now);
        await _db
            .into(_db.practiceBankRows)
            .insertOnConflictUpdate(
              PracticeBankRowsCompanion(
                id: Value(bank.id),
                title: Value(bank.title),
                source: Value(bank.source),
                ord: Value(i),
                createdAt: Value(bank.createdAt),
                updatedAt: Value(stamp),
                deletedAt: const Value<int?>(null),
              ),
            );
      }
      for (final old in oldBanks) {
        if (keptBanks.contains(old.id) || old.deletedAt != null) continue;
        final stamp = _nextStamp(old.updatedAt, now);
        await _db
            .into(_db.practiceBankRows)
            .insertOnConflictUpdate(
              PracticeBankRowsCompanion(
                id: Value(old.id),
                title: Value(old.title),
                source: Value(old.source),
                ord: Value(old.ord),
                createdAt: Value(old.createdAt),
                updatedAt: Value(stamp),
                deletedAt: Value<int?>(stamp),
              ),
            );
      }

      // ── 题目（行级保存，供同步逐题 LWW） ──────────────────────────
      final oldQuestions = await _db.select(_db.practiceQuestionRows).get();
      final oldQuestionByKey = {
        for (final row in oldQuestions) _rowKey(row.bankId, row.id): row,
      };
      final keptQuestions = <String>{};
      for (final bank in data.banks) {
        for (var i = 0; i < bank.questions.length; i++) {
          final question = bank.questions[i];
          final key = _rowKey(bank.id, question.id);
          keptQuestions.add(key);
          final payload = jsonEncode(question.toJson());
          final old = oldQuestionByKey[key];
          final changed =
              old == null ||
              old.deletedAt != null ||
              old.ord != i ||
              old.payloadJson != payload;
          if (!changed) continue;
          final stamp = _nextStamp(old?.updatedAt, now);
          await _db
              .into(_db.practiceQuestionRows)
              .insertOnConflictUpdate(
                PracticeQuestionRowsCompanion(
                  bankId: Value(bank.id),
                  id: Value(question.id),
                  ord: Value(i),
                  payloadJson: Value(payload),
                  updatedAt: Value(stamp),
                  deletedAt: const Value<int?>(null),
                ),
              );
        }
      }
      for (final old in oldQuestions) {
        final key = _rowKey(old.bankId, old.id);
        if (keptQuestions.contains(key) || old.deletedAt != null) continue;
        final stamp = _nextStamp(old.updatedAt, now);
        await _db
            .into(_db.practiceQuestionRows)
            .insertOnConflictUpdate(
              PracticeQuestionRowsCompanion(
                bankId: Value(old.bankId),
                id: Value(old.id),
                ord: Value(old.ord),
                payloadJson: Value(old.payloadJson),
                updatedAt: Value(stamp),
                deletedAt: Value<int?>(stamp),
              ),
            );
      }

      // ── 每题统计 ────────────────────────────────────────────────
      final oldStats = await _db.select(_db.practiceStatRows).get();
      final oldStatByKey = {
        for (final row in oldStats) _rowKey(row.bankId, row.questionId): row,
      };
      final keptStats = <String>{};
      for (final entry in data.stats.entries) {
        final split = entry.key.indexOf('::');
        if (split <= 0) continue;
        final bankId = entry.key.substring(0, split);
        final questionId = entry.key.substring(split + 2);
        if (!keptBanks.contains(bankId) || questionId.isEmpty) continue;
        final key = _rowKey(bankId, questionId);
        keptStats.add(key);
        final payload = jsonEncode(entry.value.toJson());
        final old = oldStatByKey[key];
        final changed =
            old == null || old.deletedAt != null || old.payloadJson != payload;
        if (!changed) continue;
        final stamp = _nextStamp(old?.updatedAt, now);
        await _db
            .into(_db.practiceStatRows)
            .insertOnConflictUpdate(
              PracticeStatRowsCompanion(
                bankId: Value(bankId),
                questionId: Value(questionId),
                payloadJson: Value(payload),
                updatedAt: Value(stamp),
                deletedAt: const Value<int?>(null),
              ),
            );
      }
      for (final old in oldStats) {
        final key = _rowKey(old.bankId, old.questionId);
        if (keptStats.contains(key) || old.deletedAt != null) continue;
        final stamp = _nextStamp(old.updatedAt, now);
        await _db
            .into(_db.practiceStatRows)
            .insertOnConflictUpdate(
              PracticeStatRowsCompanion(
                bankId: Value(old.bankId),
                questionId: Value(old.questionId),
                payloadJson: Value(old.payloadJson),
                updatedAt: Value(stamp),
                deletedAt: Value<int?>(stamp),
              ),
            );
      }

      // ── 本机元数据（不进同步包） ──────────────────────────────────
      final activeJson = data.activeSession == null
          ? ''
          : jsonEncode(data.activeSession!.toJson());
      if ((meta[_activeSessionKey] ?? '') != activeJson) {
        await _putMeta(_activeSessionKey, activeJson);
      }
      if ((meta[_aiReasoningKey] ?? '') != data.aiReasoningEffort) {
        await _putMeta(_aiReasoningKey, data.aiReasoningEffort);
      }
      final activeExamJson = data.activeExam == null
          ? ''
          : jsonEncode(data.activeExam!.toJson());
      if ((meta[_activeExamKey] ?? '') != activeExamJson) {
        await _putMeta(_activeExamKey, activeExamJson);
      }
      final examHistoryJson = data.examHistory.isEmpty
          ? ''
          : jsonEncode([
              for (final record in data.examHistory) record.toJson(),
            ]);
      if ((meta[_examHistoryKey] ?? '') != examHistoryJson) {
        await _putMeta(_examHistoryKey, examHistoryJson);
      }
    });
  }

  int _nextStamp(int? previous, int now) {
    if (previous == null) return now;
    return now > previous ? now : previous + 1;
  }

  String _rowKey(String bankId, String id) => '$bankId\u0000$id';
}
