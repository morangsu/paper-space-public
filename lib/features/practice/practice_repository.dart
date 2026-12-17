import 'dart:async';

import 'package:uuid/uuid.dart';

import 'practice_import.dart';
import 'practice_models.dart';
import 'practice_store.dart';

/// 刷题模块的数据访问层。
///
/// 所有写入串行化，避免快速连续作答时互相覆盖 JSON 文件。
class PracticeRepository {
  PracticeRepository(this._store);

  final PracticeStore _store;
  Future<void> _tail = Future<void>.value();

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

  Future<PracticeData> load() => _store.load();

  Future<PracticeBank> importBank(PracticeImportResult result) {
    return _locked(() async {
      final data = await _store.load();
      final bank = PracticeBank(
        id: const Uuid().v4(),
        title: result.title.trim().isEmpty ? '未命名题库' : result.title.trim(),
        source: result.source.trim(),
        createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
        questions: List.unmodifiable(result.questions),
      );
      await _store.save(
        data.copyWith(banks: [...data.banks, bank]),
      );
      return bank;
    });
  }

  Future<void> deleteBank(String bankId) {
    return _locked(() async {
      final data = await _store.load();
      final banks = data.banks.where((b) => b.id != bankId).toList();
      final prefix = '$bankId::';
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..removeWhere((key, _) => key.startsWith(prefix));
      await _store.save(data.copyWith(banks: banks, stats: stats));
    });
  }

  Future<void> recordObjectiveAttempt({
    required String bankId,
    required String questionId,
    required bool correct,
    required String userAnswer,
  }) {
    return _locked(() async {
      final data = await _store.load();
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
      );
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..[key] = updated;
      await _store.save(data.copyWith(stats: stats));
    });
  }

  Future<void> recordSubjectiveAttempt({
    required String bankId,
    required String questionId,
    required double score,
    required double maxScore,
  }) {
    return _locked(() async {
      final data = await _store.load();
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
      );
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..[key] = updated;
      await _store.save(data.copyWith(stats: stats));
    });
  }

  Future<void> resetBankStats(String bankId) {
    return _locked(() async {
      final data = await _store.load();
      final prefix = '$bankId::';
      final stats = Map<String, PracticeQuestionStats>.from(data.stats)
        ..removeWhere((key, _) => key.startsWith(prefix));
      await _store.save(data.copyWith(stats: stats));
    });
  }
}
