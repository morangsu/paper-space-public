import 'dart:async';

import 'package:uuid/uuid.dart';

import 'practice_ai_answer.dart';
import 'practice_exam.dart';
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

  Future<Map<String, PracticeAiAnswer>> loadAiAnswers() =>
      _store.loadAiAnswers();

  Future<void> saveAiAnswers(Map<String, PracticeAiAnswer> answers) =>
      _locked(() => _store.saveAiAnswers(answers));

  /// 增量写入单题缓存：先读取当前 store 再合并，避免多页面用旧快照覆盖新条目。
  Future<void> saveAiAnswer(String key, PracticeAiAnswer answer) {
    return _locked(() async {
      final cache = await _store.loadAiAnswers();
      final next = Map<String, PracticeAiAnswer>.from(cache)..[key] = answer;
      await _store.saveAiAnswers(prunePracticeAiAnswerCache(next));
    });
  }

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
      await _saveCached(
        data.copyWith(
          banks: banks,
          stats: stats,
          clearActiveExam: data.activeExam?.bankId == existing.id,
        ),
      );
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
          clearActiveExam: data.activeExam?.bankId == bankId,
          examHistory: data.examHistory
              .where((record) => record.bankId != bankId)
              .toList(growable: false),
        ),
      );
      try {
        final cache = await _store.loadAiAnswers();
        final filtered = <String, PracticeAiAnswer>{
          for (final entry in cache.entries)
            if (!entry.key.startsWith('$bankId::')) entry.key: entry.value,
        };
        if (filtered.length != cache.length) {
          await _store.saveAiAnswers(filtered);
        }
      } catch (_) {
        // 缓存清理失败不影响题库删除。
      }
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
    String answer = '',
    String source = '',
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
      final passRate = safeScore / safeMax;
      final lowScore = passRate < practiceSubjectivePassRate;
      final updated = old.copyWith(
        subjectiveAttempts: old.subjectiveAttempts + 1,
        subjectiveScoreSum: old.subjectiveScoreSum + safeScore,
        subjectiveMaxSum: old.subjectiveMaxSum + safeMax,
        lastSubjectiveFeedback: feedback,
        lastSubjectiveScore: safeScore,
        lastSubjectiveMax: safeMax,
        lastSubjectiveAt: DateTime.now().toUtc().millisecondsSinceEpoch,
        lastSubjectiveAnswer: answer,
        lastSubjectiveSource: source,
        // 低分进入错题本；高分不自动清除，只在错题本显示“可移出”标记。
        subjectiveWrong: old.hasSubjectiveWrongRecord || lowScore,
        wrongCleared: lowScore ? false : old.wrongCleared,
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

  /// 批量把若干题移出错题本（或多选题/一键移出达标主观题），只写一次。
  Future<void> setWrongClearedMany(
    String bankId,
    Iterable<String> questionIds, {
    bool cleared = true,
  }) {
    final ids = questionIds.toSet();
    if (ids.isEmpty) return Future<void>.value();
    return _locked(() async {
      final data = await _loadCached();
      final stats = Map<String, PracticeQuestionStats>.from(data.stats);
      var changed = false;
      for (final questionId in ids) {
        final key = statsKey(bankId, questionId);
        final old = stats[key];
        if (old == null) continue;
        stats[key] = old.copyWith(wrongCleared: cleared);
        changed = true;
      }
      if (!changed) return;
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

  Future<void> saveActiveExam(PracticeExamSession session) {
    return _locked(() async {
      final data = await _loadCached();
      await _saveCached(data.copyWith(activeExam: session));
    });
  }

  Future<void> clearActiveExam() {
    return _locked(() async {
      final data = await _loadCached();
      if (data.activeExam == null) return;
      await _saveCached(data.copyWith(clearActiveExam: true));
    });
  }

  /// 交卷：一次保存内完成客观题统计更新、写入考试记录并清空未完成会话。
  ///
  /// 未作答也按一次错误尝试记录（`lastAnswer='未作答'`），与「重做错题」
  /// 口径一致；返回值是最终落库的考试记录。
  Future<PracticeExamRecord> submitExam({
    required PracticeExamSession session,
    required int submittedAt,
    bool autoSubmitted = false,
    String? recordId,
  }) {
    return _locked(() async {
      final data = await _loadCached();
      final bank = data.bankById(session.bankId);
      if (bank == null) {
        throw const PracticeStoreException('题库已不存在，无法交卷');
      }
      final record = gradePracticeExam(
        bank: bank,
        session: session,
        submittedAt: submittedAt,
        autoSubmitted: autoSubmitted,
        id: recordId ?? const Uuid().v4(),
      );
      final stats = Map<String, PracticeQuestionStats>.from(data.stats);
      for (final result in record.results) {
        final key = statsKey(session.bankId, result.questionId);
        final old = stats[key] ?? const PracticeQuestionStats();
        final correct = result.correct;
        stats[key] = old.copyWith(
          attempts: old.attempts + 1,
          correct: old.correct + (correct ? 1 : 0),
          wrong: old.wrong + (correct ? 0 : 1),
          lastWrongAt: correct ? old.lastWrongAt : submittedAt,
          lastCorrect: correct,
          lastAnswer: result.answered ? result.userAnswer : '未作答',
          wrongCleared: correct ? old.wrongCleared : false,
        );
      }
      final history = <PracticeExamRecord>[record, ...data.examHistory];
      if (history.length > PracticeData.maxExamHistory) {
        history.removeRange(PracticeData.maxExamHistory, history.length);
      }
      await _saveCached(
        data.copyWith(
          stats: stats,
          examHistory: List.unmodifiable(history),
          clearActiveExam: true,
        ),
      );
      return record;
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
      try {
        await _store.saveAiAnswers(<String, PracticeAiAnswer>{});
      } catch (_) {
        // 缓存清理失败不影响备份恢复。
      }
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
          clearActiveExam: data.activeExam?.bankId == bankId,
          examHistory: data.examHistory
              .where((record) => record.bankId != bankId)
              .toList(growable: false),
        ),
      );
    });
  }
}
