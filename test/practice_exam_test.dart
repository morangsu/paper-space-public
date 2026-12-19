import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_exam.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_repository.dart';
import 'package:paper_space/features/practice/practice_sqlite_store.dart';
import 'package:paper_space/features/practice/practice_stats.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeBank practiceBank() => const PracticeBank(
  id: 'b1',
  title: '模考测试',
  source: '',
  createdAt: 0,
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
      type: PracticeQuestionType.multiple,
      stem: '选出偶数',
      options: ['2', '3', '4'],
      correctOptions: [0, 2],
    ),
    PracticeQuestion(
      id: 'q3',
      chapter: '第二章',
      type: PracticeQuestionType.judge,
      stem: '地球是圆的',
      judgeAnswer: true,
    ),
    PracticeQuestion(
      id: 'q4',
      chapter: '第二章',
      type: PracticeQuestionType.fill,
      stem: '2+2=?',
      blanks: [
        ['4', '四'],
      ],
    ),
    PracticeQuestion(
      id: 'q5',
      chapter: '第二章',
      type: PracticeQuestionType.subjective,
      stem: '简述',
      referenceAnswer: '参考',
    ),
  ],
);

PracticeExamSession _session({
  List<String>? ids,
  Map<String, PracticeExamAnswer>? answers,
  int index = 0,
}) => PracticeExamSession(
  bankId: 'b1',
  questionIds: ids ?? const ['q1', 'q2', 'q3', 'q4'],
  index: index,
  startedAt: 1000,
  timeLimitMs: 600000,
  optionSeed: 7,
  answers: answers ?? const {},
);

void main() {
  test('模拟考统一判分：全对、错题、未作答与已删除题目', () {
    final bank = practiceBank();
    final allRight = gradePracticeExam(
      bank: bank,
      session: _session(
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [1]),
          'q2': PracticeExamAnswer(selectedOptions: [0, 2]),
          'q3': PracticeExamAnswer(selectedOptions: [0]),
          'q4': PracticeExamAnswer(fillInputs: ['4']),
        },
      ),
      submittedAt: 61000,
      autoSubmitted: false,
      id: 'r1',
    );
    expect(allRight.total, 4);
    expect(allRight.correct, 4);
    expect(allRight.unanswered, 0);
    expect(allRight.wrong, 0);
    expect(allRight.scoreRate, 1);
    expect(allRight.durationMs, 60000);

    final mixed = gradePracticeExam(
      bank: bank,
      session: _session(
        ids: const ['q1', 'q2', 'q3', 'q4', 'gone'],
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [0]),
          'q3': PracticeExamAnswer(selectedOptions: [1]),
          'q4': PracticeExamAnswer(fillInputs: ['四']),
        },
      ),
      submittedAt: 2000,
      autoSubmitted: true,
      id: 'r2',
    );
    expect(mixed.total, 5);
    expect(mixed.correct, 1);
    expect(mixed.wrong, 2);
    expect(mixed.unanswered, 2);
    expect(mixed.scoreRate, closeTo(0.2, 0.0001));
    expect(mixed.autoSubmitted, isTrue);
    expect(mixed.durationMs, 1000);
    expect(
      mixed.results.singleWhere((r) => r.questionId == 'gone').chapter,
      '已删除题目',
    );
    expect(
      mixed.results.singleWhere((r) => r.questionId == 'q2').answered,
      isFalse,
    );
  });

  test('交卷一次保存：更新统计、写考试记录并清空未完成会话', () async {
    final store = MemoryPracticeStore(PracticeData(banks: [practiceBank()]));
    final repo = PracticeRepository(store);
    final session = _session(
      answers: const {
        'q1': PracticeExamAnswer(selectedOptions: [1]),
        'q2': PracticeExamAnswer(selectedOptions: [0, 2]),
        'q3': PracticeExamAnswer(selectedOptions: [1]),
      },
    );
    await repo.saveActiveExam(session);
    expect((await repo.load()).activeExam, isNotNull);

    final record = await repo.submitExam(
      session: session,
      submittedAt: 5000,
      recordId: 'exam-1',
    );
    expect(record.correct, 2);
    expect(record.wrong, 1);
    expect(record.unanswered, 1);
    final data = await repo.load();
    expect(data.activeExam, isNull);
    expect(data.examHistory, hasLength(1));
    expect(data.examHistory.single.id, 'exam-1');
    final q1 = data.statsFor('b1', 'q1');
    expect(q1.attempts, 1);
    expect(q1.correct, 1);
    expect(q1.lastAnswer, 'B');
    final q2 = data.statsFor('b1', 'q2');
    expect(q2.correct, 1);
    expect(q2.lastAnswer, 'AC');
    final q3 = data.statsFor('b1', 'q3');
    expect(q3.wrong, 1);
    expect(q3.lastAnswer, '错误');
    expect(q3.lastCorrect, isFalse);
    final q4 = data.statsFor('b1', 'q4');
    expect(q4.wrong, 1);
    expect(q4.lastAnswer, '未作答');
    expect(q4.lastCorrect, isFalse);
  });

  test('考试记录最多保留 50 条且最新在前', () async {
    final store = MemoryPracticeStore(PracticeData(banks: [practiceBank()]));
    final repo = PracticeRepository(store);
    for (var i = 0; i < 55; i++) {
      final session = PracticeExamSession(
        bankId: 'b1',
        questionIds: const ['q1'],
        startedAt: i * 1000,
        timeLimitMs: 0,
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [1]),
        },
      );
      await repo.submitExam(
        session: session,
        submittedAt: i * 1000 + 500,
        recordId: 'r$i',
      );
    }
    final data = await repo.load();
    expect(data.examHistory, hasLength(PracticeData.maxExamHistory));
    expect(data.examHistory.first.id, 'r54');
    expect(data.examHistory.last.id, 'r5');
  });

  test('删除题库或重置统计会清理该题库的考试会话与记录', () async {
    final bank = practiceBank();
    final record = gradePracticeExam(
      bank: bank,
      session: _session(),
      submittedAt: 2000,
      autoSubmitted: true,
      id: 'r1',
    );
    final base = PracticeData(
      banks: [bank],
      activeExam: _session(),
      examHistory: [record],
    );

    final deleteStore = MemoryPracticeStore(base);
    final deleteRepo = PracticeRepository(deleteStore);
    await deleteRepo.deleteBank('b1');
    final afterDelete = await deleteRepo.load();
    expect(afterDelete.activeExam, isNull);
    expect(afterDelete.examHistory, isEmpty);

    final resetStore = MemoryPracticeStore(base);
    final resetRepo = PracticeRepository(resetStore);
    await resetRepo.resetBankStats('b1');
    final afterReset = await resetRepo.load();
    expect(afterReset.activeExam, isNull);
    expect(afterReset.examHistory, isEmpty);
  });

  test('PracticeData JSON 往返保留模拟考会话与历史', () {
    final bank = practiceBank();
    final record = gradePracticeExam(
      bank: bank,
      session: _session(
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [1]),
        },
      ),
      submittedAt: 2000,
      autoSubmitted: false,
      id: 'r1',
    );
    final data = PracticeData(
      banks: [bank],
      activeExam: _session(
        index: 2,
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [1]),
          'q4': PracticeExamAnswer(fillInputs: ['4']),
        },
      ),
      examHistory: [record],
    );
    final decoded = PracticeData.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(data.toJson())) as Map),
    );
    expect(decoded.activeExam?.bankId, 'b1');
    expect(decoded.activeExam?.index, 2);
    expect(decoded.activeExam?.questionIds, ['q1', 'q2', 'q3', 'q4']);
    expect(decoded.activeExam?.answers['q1']?.selectedOptions, [1]);
    expect(decoded.activeExam?.answers['q4']?.fillInputs, ['4']);
    expect(decoded.examHistory, hasLength(1));
    expect(decoded.examHistory.single.id, 'r1');
    expect(decoded.examHistory.single.correct, 1);
    expect(decoded.examHistory.single.total, 4);
  });

  test('模拟考记录 CSV 导出摘要与错题 ID', () {
    final record = gradePracticeExam(
      bank: practiceBank(),
      session: _session(
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [1]),
          'q2': PracticeExamAnswer(selectedOptions: [0, 2]),
        },
      ),
      submittedAt: 2000,
      autoSubmitted: false,
      id: 'r1',
    );
    final csv = buildExamHistoryCsv(PracticeData(examHistory: [record]));
    expect(csv, contains('模考测试'));
    expect(csv, contains('50.0%'));
    expect(csv, contains('q3 q4'));
    expect(csv, contains('否'));
  });

  test('DriftPracticeStore 持久化模拟考 meta，旧 meta 损坏时忽略不阻断', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final store = DriftPracticeStore(db, legacyStore: MemoryPracticeStore());
    final record = gradePracticeExam(
      bank: practiceBank(),
      session: _session(),
      submittedAt: 2000,
      autoSubmitted: false,
      id: 'r1',
    );
    final data = PracticeData(
      banks: [practiceBank()],
      activeExam: _session(index: 1),
      examHistory: [record],
    );
    await store.save(data);
    final loaded = await store.load();
    expect(loaded.activeExam?.index, 1);
    expect(loaded.examHistory.single.id, 'r1');
    expect(loaded.banks.single.title, '模考测试');

    await db
        .into(db.practiceMetaRows)
        .insertOnConflictUpdate(
          PracticeMetaRowsCompanion.insert(
            key: 'active_exam_v1',
            value: '{bad json',
          ),
        );
    final recovered = await store.load();
    expect(recovered.activeExam, isNull);
    expect(recovered.examHistory.single.id, 'r1');
  });
}
