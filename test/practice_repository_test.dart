import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_import.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_repository.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeImportResult _importResult() => const PracticeImportResult(
  title: '测试题库',
  source: 'unit',
  questions: [
    PracticeQuestion(
      id: 'q1',
      chapter: '第一章',
      type: PracticeQuestionType.single,
      stem: '1+1=?',
      options: ['1', '2'],
      correctOptions: [1],
    ),
    PracticeQuestion(
      id: 'q2',
      chapter: '第一章',
      type: PracticeQuestionType.subjective,
      stem: '论述',
      referenceAnswer: '参考',
      scoringPoints: ['要点'],
      maxScore: 10,
    ),
  ],
);

void main() {
  test('导入、客观题作答与主观题评分统计', () async {
    final repo = PracticeRepository(MemoryPracticeStore());
    final bank = await repo.importBank(_importResult());
    expect(bank.id, isNotEmpty);
    var data = await repo.load();
    expect(data.banks, hasLength(1));
    expect(data.banks.single.questions, hasLength(2));

    await repo.recordObjectiveAttempt(
      bankId: bank.id,
      questionId: 'q1',
      correct: false,
      userAnswer: 'A',
    );
    await repo.recordObjectiveAttempt(
      bankId: bank.id,
      questionId: 'q1',
      correct: true,
      userAnswer: 'B',
    );
    await repo.recordSubjectiveAttempt(
      bankId: bank.id,
      questionId: 'q2',
      score: 8,
      maxScore: 10,
    );
    await repo.recordSubjectiveAttempt(
      bankId: bank.id,
      questionId: 'q2',
      score: 6,
      maxScore: 10,
    );
    data = await repo.load();
    final objective = data.statsFor(bank.id, 'q1');
    expect(objective.attempts, 2);
    expect(objective.correct, 1);
    expect(objective.wrong, 1);
    expect(objective.lastAnswer, 'B');
    expect(objective.lastCorrect, isTrue);
    expect(objective.lastWrongAt, isNotNull);
    final subjective = data.statsFor(bank.id, 'q2');
    expect(subjective.wrong, 0);
    expect(subjective.subjectiveAttempts, 2);
    expect(subjective.subjectiveScoreSum, 14);
    expect(subjective.subjectiveMaxSum, 20);
    expect(subjective.subjectiveScoreRate, closeTo(0.7, 0.0001));

    await repo.resetBankStats(bank.id);
    data = await repo.load();
    expect(data.statsFor(bank.id, 'q1').attempts, 0);
    expect(data.statsFor(bank.id, 'q2').subjectiveAttempts, 0);

    await repo.deleteBank(bank.id);
    data = await repo.load();
    expect(data.banks, isEmpty);
  });

  test('并发记录不会互相覆盖', () async {
    final repo = PracticeRepository(MemoryPracticeStore());
    final bank = await repo.importBank(_importResult());
    await Future.wait([
      for (var i = 0; i < 10; i++)
        repo.recordObjectiveAttempt(
          bankId: bank.id,
          questionId: 'q1',
          correct: i.isEven,
          userAnswer: i.isEven ? 'B' : 'A',
        ),
    ]);
    final data = await repo.load();
    expect(data.statsFor(bank.id, 'q1').attempts, 10);
    expect(data.statsFor(bank.id, 'q1').correct, 5);
    expect(data.statsFor(bank.id, 'q1').wrong, 5);
  });

  test('文件存储往返，且损坏文件给出可展示错误', () async {
    final dir = await Directory.systemTemp.createTemp('paper_space_practice_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = FilePracticeStore(directoryProvider: () async => dir);
    final repo = PracticeRepository(store);
    final bank = await repo.importBank(_importResult());
    await repo.recordObjectiveAttempt(
      bankId: bank.id,
      questionId: 'q1',
      correct: true,
      userAnswer: 'B',
    );
    final loaded = await repo.load();
    expect(loaded.banks.single.title, '测试题库');
    expect(loaded.statsFor(bank.id, 'q1').correct, 1);
    final file = File('${dir.path}${Platform.pathSeparator}practice_v1.json');
    expect(await file.exists(), isTrue);
    final backup = File('${file.path}.bak');
    expect(await backup.exists(), isTrue);
    await file.writeAsString('{bad json');
    final recovered = await store.load();
    expect(recovered.banks.single.title, '测试题库');
    expect(recovered.statsFor(bank.id, 'q1').correct, 1);
    await backup.delete();
    await file.writeAsString('{bad json');
    await expectLater(
      store.load(),
      throwsA(isA<PracticeStoreException>()),
    );
  });
}
