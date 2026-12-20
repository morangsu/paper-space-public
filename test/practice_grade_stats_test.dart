import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_grade.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_stats.dart';

PracticeQuestion _q(
  String id,
  String chapter,
  PracticeQuestionType type, {
  List<int> correctOptions = const [],
  bool? judgeAnswer,
  List<List<String>> blanks = const [],
  double maxScore = 10,
  String stem = '题干',
}) => PracticeQuestion(
  id: id,
  chapter: chapter,
  type: type,
  stem: stem,
  options: type == PracticeQuestionType.single ||
          type == PracticeQuestionType.multiple
      ? const ['甲', '乙', '丙', '丁']
      : const [],
  correctOptions: correctOptions,
  judgeAnswer: judgeAnswer,
  blanks: blanks,
  maxScore: maxScore,
);

void main() {
  test('客观题自动判分：单选/多选/判断/填空', () {
    final single = _q(
      's',
      'c',
      PracticeQuestionType.single,
      correctOptions: [1],
    );
    expect(
      gradePracticeObjective(single, selectedOptions: {1}, fillInputs: const []),
      isTrue,
    );
    expect(
      gradePracticeObjective(single, selectedOptions: {0}, fillInputs: const []),
      isFalse,
    );
    final multiple = _q(
      'm',
      'c',
      PracticeQuestionType.multiple,
      correctOptions: [0, 2],
    );
    expect(
      gradePracticeObjective(multiple, selectedOptions: {2, 0}, fillInputs: const []),
      isTrue,
    );
    expect(
      gradePracticeObjective(multiple, selectedOptions: {0}, fillInputs: const []),
      isFalse,
    );
    final judge = _q(
      'j',
      'c',
      PracticeQuestionType.judge,
      judgeAnswer: false,
    );
    expect(
      gradePracticeObjective(judge, selectedOptions: {1}, fillInputs: const []),
      isTrue,
    );
    final fill = _q(
      'f',
      'c',
      PracticeQuestionType.fill,
      blanks: [
        ['Stack', '栈'],
        ['TCP'],
      ],
    );
    expect(
      gradePracticeObjective(
        fill,
        selectedOptions: const {},
        fillInputs: const [' 栈 ', 'tcp'],
      ),
      isTrue,
    );
    expect(
      gradePracticeObjective(
        fill,
        selectedOptions: const {},
        fillInputs: const ['队列', 'tcp'],
      ),
      isFalse,
    );
  });

  test('章节统计：错误率只算客观题，主观题单独算得分率', () {
    final single = _q(
      's',
      '一',
      PracticeQuestionType.single,
      correctOptions: [0],
      stem: '题干,含逗号',
    );
    final subj = _q(
      'z',
      '一',
      PracticeQuestionType.subjective,
      maxScore: 10,
    );
    final judge = _q(
      'j',
      '二',
      PracticeQuestionType.judge,
      judgeAnswer: true,
    );
    final bank = PracticeBank(
      id: 'b',
      title: 't',
      source: '',
      createdAt: 0,
      questions: [single, subj, judge],
    );
    final data = PracticeData(
      banks: [bank],
      stats: {
        statsKey('b', 's'): const PracticeQuestionStats(
          attempts: 2,
          correct: 1,
          wrong: 1,
          lastAnswer: 'A',
          lastWrongAt: 1766000000000,
        ),
        statsKey('b', 'z'): const PracticeQuestionStats(
          subjectiveAttempts: 2,
          subjectiveScoreSum: 15,
          subjectiveMaxSum: 20,
        ),
      },
    );
    final summaries = buildChapterSummaries(bank, data);
    expect(summaries, hasLength(2));
    final first = summaries.first;
    expect(first.chapter, '一');
    expect(first.questionCount, 2);
    expect(first.objectiveCount, 1);
    expect(first.subjectiveCount, 1);
    expect(first.answeredQuestions, 1);
    expect(first.wrongQuestions, 1);
    expect(first.errorRate, 0.5);
    expect(first.subjectiveScoreRate, 0.75);
    final overall = buildOverallSummary(bank, data);
    expect(overall.wrongQuestions, 1);
    expect(overall.subjectiveAttempts, 2);
    expect(overall.subjectiveScoreRate, 0.75);
    final csv = buildChapterStatsCsv(bank, data);
    expect(csv, contains('章节,题目数,客观题数'));
    expect(csv, contains('一,2,1,1,0,1,1,50.0%,50.0%,1,2,75.0%'));
    final wrongCsv = buildWrongQuestionsCsv(bank, data);
    expect(wrongCsv, contains('"题干,含逗号"'));
    expect(wrongCsv, contains('单选'));
    expect(wrongCsv, isNot(contains('主观题')));
  });

  test('CSV 导出中和 = + - @ 开头的公式注入', () {
    final q = _q(
      's',
      '=1+1',
      PracticeQuestionType.single,
      correctOptions: [0],
      stem: '+SUM(A1)',
    );
    final bank = PracticeBank(
      id: 'b',
      title: 't',
      source: '',
      createdAt: 0,
      questions: [q],
    );
    final data = PracticeData(
      banks: [bank],
      stats: {
        statsKey('b', 's'): const PracticeQuestionStats(
          attempts: 1,
          wrong: 1,
          lastAnswer: '@A',
          lastWrongAt: 1766000000000,
        ),
      },
    );
    final chapterCsv = buildChapterStatsCsv(bank, data);
    expect(chapterCsv, contains("'=1+1"));
    final wrongCsv = buildWrongQuestionsCsv(bank, data);
    expect(wrongCsv, contains("'+SUM(A1)"));
    expect(wrongCsv, contains("'@A"));
  });
}
