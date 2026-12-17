import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_export.dart';
import 'package:paper_space/features/practice/practice_import.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_repository.dart';
import 'package:paper_space/features/practice/practice_stats.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeQuestion _q(String id, {PracticeQuestionType type = PracticeQuestionType.single}) =>
    PracticeQuestion(
      id: id,
      chapter: 'c',
      type: type,
      stem: 'stem-$id',
      options: type == PracticeQuestionType.single ||
              type == PracticeQuestionType.multiple
          ? const ['a', 'b']
          : const [],
      correctOptions: type == PracticeQuestionType.single
          ? const [0]
          : type == PracticeQuestionType.multiple
          ? const [0, 1]
          : const [],
      judgeAnswer: type == PracticeQuestionType.judge ? true : null,
      blanks: type == PracticeQuestionType.fill ? const [['x']] : const [],
      referenceAnswer: type == PracticeQuestionType.subjective ? 'ref' : '',
      scoringPoints: type == PracticeQuestionType.subjective
          ? const ['point']
          : const [],
    );

PracticeImportResult _result(String title, List<PracticeQuestion> questions) =>
    PracticeImportResult(title: title, source: '', questions: questions);

void main() {
  test('合并/替换同名题库：合并按 id 去重，替换清理已不存在的题统计', () async {
    final repo = PracticeRepository(MemoryPracticeStore());
    final bank = await repo.importBank(_result('B', [_q('q1'), _q('q2')]));
    await repo.recordObjectiveAttempt(
      bankId: bank.id,
      questionId: 'q1',
      correct: false,
      userAnswer: 'B',
    );
    final merged = await repo.importBank(
      _result('B', [_q('q2'), _q('q3')]),
      mode: PracticeImportMode.merge,
      targetBankId: bank.id,
    );
    expect(merged.questions.map((q) => q.id), ['q1', 'q2', 'q3']);
    expect((await repo.load()).statsFor(bank.id, 'q1').wrong, 1);
    final replaced = await repo.importBank(
      _result('B', [_q('q2')]),
      mode: PracticeImportMode.replace,
      targetBankId: bank.id,
    );
    expect(replaced.questions.map((q) => q.id), ['q2']);
    final data = await repo.load();
    expect(data.statsFor(bank.id, 'q1').attempts, 0);
    expect(data.banks, hasLength(1));
  });

  test('断点会话保存与清除', () async {
    final repo = PracticeRepository(MemoryPracticeStore());
    final bank = await repo.importBank(_result('B', [_q('q1'), _q('q2')]));
    await repo.saveActiveSession(
      PracticeActiveSession(
        bankId: bank.id,
        questionIds: const ['q1', 'q2'],
        index: 1,
        answeredIds: const ['q1'],
        objectiveCorrect: 1,
      ),
    );
    final data = await repo.load();
    expect(data.activeSession?.index, 1);
    expect(data.activeSession?.answeredCount, 1);
    expect(data.activeSession?.objectiveCorrect, 1);
    expect(exportJsonHasActiveSession(data), isTrue);
    await repo.clearActiveSession();
    expect((await repo.load()).activeSession, isNull);
  });

  test('移出错题本后不再计入错题数和错题 CSV，再次答错会恢复', () async {
    final repo = PracticeRepository(MemoryPracticeStore());
    final bank = await repo.importBank(_result('B', [_q('q1')]));
    await repo.recordObjectiveAttempt(
      bankId: bank.id,
      questionId: 'q1',
      correct: false,
      userAnswer: 'B',
    );
    await repo.setWrongCleared(bank.id, 'q1', cleared: true);
    var data = await repo.load();
    expect(buildOverallSummary(data.banks.single, data).wrongQuestions, 0);
    expect(buildWrongQuestionsCsv(data.banks.single, data), isNot(contains('q1')));
    await repo.recordObjectiveAttempt(
      bankId: bank.id,
      questionId: 'q1',
      correct: false,
      userAnswer: 'A',
    );
    data = await repo.load();
    expect(data.statsFor(bank.id, 'q1').wrongCleared, isFalse);
    expect(buildOverallSummary(data.banks.single, data).wrongQuestions, 1);
  });

  test('主观题反馈保存、推理强度设置和备份往返', () async {
    final repo = PracticeRepository(MemoryPracticeStore());
    final bank = await repo.importBank(
      _result('B', [_q('z', type: PracticeQuestionType.subjective)]),
    );
    await repo.recordSubjectiveAttempt(
      bankId: bank.id,
      questionId: 'z',
      score: 7,
      maxScore: 10,
      feedback: '还差一点',
    );
    await repo.setReasoningEffort('high');
    final data = await repo.load();
    final stats = data.statsFor(bank.id, 'z');
    expect(stats.lastSubjectiveFeedback, '还差一点');
    expect(stats.lastSubjectiveScore, 7);
    expect(data.aiReasoningEffort, 'high');
    final backup = buildPracticeBackupJson(data);
    final restored = parsePracticeBackupJson(backup);
    expect(restored.aiReasoningEffort, 'high');
    expect(restored.statsFor(bank.id, 'z').subjectiveAttempts, 1);
    expect(
      () => parsePracticeBackupJson('{"foo":1}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('题库导出 JSON 可重新导入五种题型', () {
    final bank = PracticeBank(
      id: 'b',
      title: '全题型',
      source: 's',
      createdAt: 0,
      questions: [
        _q('s'),
        _q('m', type: PracticeQuestionType.multiple),
        _q('j', type: PracticeQuestionType.judge),
        _q('f', type: PracticeQuestionType.fill),
        _q('z', type: PracticeQuestionType.subjective),
      ],
    );
    // 给多选一个正确答案；其余类型用构造器默认。
    final exported = buildPracticeBankJson(bank);
    final parsed = parsePracticeBankJson(exported);
    expect(parsed.title, '全题型');
    expect(parsed.questions.map((q) => q.type), [
      PracticeQuestionType.single,
      PracticeQuestionType.multiple,
      PracticeQuestionType.judge,
      PracticeQuestionType.fill,
      PracticeQuestionType.subjective,
    ]);
    expect(parsed.questions[3].blanks.single, ['x']);
  });
}

bool exportJsonHasActiveSession(PracticeData data) {
  final backup = buildPracticeBackupJson(data);
  return backup.contains('activeSession');
}
