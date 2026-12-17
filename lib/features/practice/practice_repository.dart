import 'dart:async';

import 'package:uuid/uuid.dart';

import 'practice_import.dart';
import 'practice_models.dart';
import 'practice_store.dart';

/// 刷题模块的数据访问层。
///
/// 所有写入串行化，避免快速连续作答时互相覆盖 JSON 文件；
/// 读取走内存缓存，避免每答一题都重新解析整个 JSON。
class PracticeRepository {
  PracticeRepository(this._store);

  final PracticeStore _store;
  Future<void> _tail = Future<void>.value();
  PracticeData? _cache;

  Future<T> _locked<T>(Future<T> Function() action) async {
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

  Future<PracticeData> _loadCached() async {
    final cached = _cache;
    if (cached != null) return cached;
    final loaded = await _store.load();
    _cache = loaded;
    return loaded;
  }

  Future<void> _saveCached(PracticeData data) async {
    await _store.save(data);
    _cache = data;
  }

  Future<PracticeData> load() => _loadCached();

  Future<PracticeBank> importBank(
    PracticeImportResult result, {
    PracticeImportMode mode = PracticeImportMode.addNew,
    String? targetBankId,
  }) {
    return _locked(() async {
      final data = await _loadCached();
      final title = result.title.trim().isEmpty ? '未命名题库' : result.title.trim();
      final existingIndex = _findBankIndex(data, targetBankId, title);
      if (mode == PracticeImportMode.addNew || existingIndex < 0) {
        final bank = PracticeBank(
          id: const Uuid().v4(),
          title: title,
          source: result.source.trim(),
          createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          questions: List.unmodifiable(result.questions),
        );
        await _saveCached(data.copyWith(banks: [...data.banks, bank]));
        return bank;
      }
      final existing = data.banks[existingIndex];
      final PracticeBank updated;
      var stats = Map<String, PracticeQuestionStats>.from(data.stats);
      if (mode == PracticeImportMode.merge) {
        final ids = {for (final q in existing.questions) q.id};
        final merged = <PracticeQuestion>[
          ...existing.questions,
          for (final q in result.questions)
            if (ids.add(q.id)) q,
        ];
        updated = existing.copyWith(questions: List.unmodifiable(merged));
      } else {
        updated = existing.copyWith(
          title: title,
          source: result.source.trim(),
          questions: List.unmodifiable(result.questions),
        );
        final validIds = {for (final q in result.questions) q.id};
        final prefix = '${existing.id}::';
        stats.removeWhere((key, _) {
          if (!key.startsWith(prefix)) return false;
          final questionId = key.substring(prefix.length);
          return !validIds.contains(questionId);
        });
      }
      final banks = [...data.banks];
      banks[existingIndex] = updated;
      await _saveCached(data.copyWith(banks: banks, stats: stats));
      return updated;
    });
  }

  int _findBankIndex(PracticeData data, String? targetBankId, String title) {
    if (targetBankId != null) {
      final byId = data.banks.indexWhere((b) => b.id == targetBankId);
      if (byId >= 0) return byId;
    }
    return data.banks.indexWhere((b) => b.title == title);
  }

  Future<void> deleteBank(String bankId) {
    return _locked(() async {
      final data = await _loadCached();
      final banks = data.banks.where((b) => b.id != bankId).toList();
      final prefix = '$bankId::';
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..removeWhere((key, _) => key.startsWith(prefix));
      await _saveCached(
        data.copyWith(
          banks: banks,
          stats: stats,
          clearActiveSession: data.activeSession?.bankId == bankId,
        ),
      );
    });
  }

  Future<void> recordObjectiveAttempt({
    required String bankId,
    required String questionId,
    required bool correct,
    required String userAnswer,
  }) {
    return _locked(() async {
      final data = await _loadCached();
      final bank = data.bankById(bankId);
      if (bank == null || bank.questionById(questionId) == null) {
        throw const PracticeStoreException('题库或题目已不存在');
      }
      final key = statsKey(bankId, questionId);
      final old = data.stats[key] ?? const PracticeQuestionStats();
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final updated = old.copyWith(
        attempts: old.attempts + 1,
        correct: old.correct + (correct ? 1 : 0),
        wrong: old.wrong + (correct ? 0 : 1),
        lastWrongAt: correct ? old.lastWrongAt : now,
        lastCorrect: correct,
        lastAnswer: userAnswer,
        wrongCleared: correct ? old.wrongCleared : false,
      );
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..[key] = updated;
      await _saveCached(data.copyWith(stats: stats));
    });
  }

  Future<void> recordSubjectiveAttempt({
    required String bankId,
    required String questionId,
    required double score,
    required double maxScore,
    String feedback = '',
  }) {
    return _locked(() async {
      final data = await _loadCached();
      final bank = data.bankById(bankId);
      if (bank == null || bank.questionById(questionId) == null) {
        throw const PracticeStoreException('题库或题目已不存在');
      }
      final safeMax = maxScore > 0 ? maxScore : 10.0;
      final safeScore = score.clamp(0, safeMax).toDouble();
      final key = statsKey(bankId, questionId);
      final old = data.stats[key] ?? const PracticeQuestionStats();
      final updated = old.copyWith(
        subjectiveAttempts: old.subjectiveAttempts + 1,
        subjectiveScoreSum: old.subjectiveScoreSum + safeScore,
        subjectiveMaxSum: old.subjectiveMaxSum + safeMax,
        lastSubjectiveFeedback: feedback,
        lastSubjectiveScore: safeScore,
        lastSubjectiveMax: safeMax,
        lastSubjectiveAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..[key] = updated;
      await _saveCached(data.copyWith(stats: stats));
    });
  }

  Future<void> setWrongCleared(
    String bankId,
    String questionId, {
    required bool cleared,
  }) {
    return _locked(() async {
      final data = await _loadCached();
      final key = statsKey(bankId, questionId);
      final old = data.stats[key] ?? const PracticeQuestionStats();
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..[key] = old.copyWith(wrongCleared: cleared);
      await _saveCached(data.copyWith(stats: stats));
    });
  }

  Future<void> saveActiveSession(PracticeActiveSession session) {
    return _locked(() async {
      final data = await _loadCached();
      await _saveCached(data.copyWith(activeSession: session));
    });
  }

  Future<void> clearActiveSession() {
    return _locked(() async {
      final data = await _loadCached();
      if (data.activeSession == null) return;
      await _saveCached(data.copyWith(clearActiveSession: true));
    });
  }

  Future<void> setReasoningEffort(String effort) {
    return _locked(() async {
      final data = await _loadCached();
      await _saveCached(data.copyWith(aiReasoningEffort: effort));
    });
  }

  Future<void> restoreBackup(PracticeData data) {
    return _locked(() async {
      await _saveCached(data);
    });
  }

  Future<void> resetBankStats(String bankId) {
    return _locked(() async {
      final data = await _loadCached();
      final prefix = '$bankId::';
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..removeWhere((key, _) => key.startsWith(prefix));
      await _saveCached(
        data.copyWith(
          stats: stats,
          clearActiveSession: data.activeSession?.bankId == bankId,
        ),
      );
    });
  }
}
