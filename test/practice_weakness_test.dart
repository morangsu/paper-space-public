import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_weakness.dart';

PracticeBank _bank() => PracticeBank(
  id: 'b1',
  title: '弱点测试',
  source: '',
  createdAt: 0,
  questions: [
    for (var i = 1; i <= 8; i++)
      PracticeQuestion(
        id: 'q$i',
        chapter: i <= 4 ? '第一章' : '第二章',
        type: PracticeQuestionType.single,
        stem: '题目 $i',
        options: const ['A', 'B'],
        correctOptions: const [1],
      ),
    const PracticeQuestion(
      id: 'sub1',
      chapter: '第一章',
      type: PracticeQuestionType.subjective,
      stem: '主观题',
    ),
  ],
);

PracticeData _data() => PracticeData(
  banks: [_bank()],
  stats: {
    // 反复错：答错 3 次
    statsKey('b1', 'q1'): const PracticeQuestionStats(
      attempts: 3,
      wrong: 3,
      lastCorrect: false,
    ),
    // 回生：答对过 2 次、最近一次答错
    statsKey('b1', 'q2'): const PracticeQuestionStats(
      attempts: 3,
      correct: 2,
      wrong: 1,
      lastCorrect: false,
    ),
    // 易忘：作答 2 次、错误率 50%
    statsKey('b1', 'q3'): const PracticeQuestionStats(
      attempts: 2,
      wrong: 2,
      lastCorrect: false,
    ),
    // 新错：只作答 1 次且答错
    statsKey('b1', 'q4'): const PracticeQuestionStats(
      attempts: 1,
      wrong: 1,
      lastCorrect: false,
    ),
    // 偶错：历史正确率较高
    statsKey('b1', 'q5'): const PracticeQuestionStats(
      attempts: 3,
      correct: 2,
      wrong: 1,
      lastCorrect: true,
    ),
    // 已掌握（手动移出错题本）不算弱点
    statsKey('b1', 'q6'): const PracticeQuestionStats(
      attempts: 3,
      wrong: 3,
      lastCorrect: false,
      wrongCleared: true,
    ),
    // 易忘：答对 1 次、答错 1 次，不满足回生
    statsKey('b1', 'q7'): const PracticeQuestionStats(
      attempts: 2,
      correct: 1,
      wrong: 1,
      lastCorrect: false,
    ),
    // 未答错
    statsKey('b1', 'q8'): const PracticeQuestionStats(
      attempts: 2,
      correct: 2,
      lastCorrect: true,
    ),
    // 主观题不参与弱点分类
    statsKey('b1', 'sub1'): const PracticeQuestionStats(
      attempts: 3,
      wrong: 3,
      lastCorrect: false,
    ),
  },
);

void main() {
  test('弱点分类覆盖五类与已掌握/未答错边界', () {
    final data = _data();
    expect(
      classifyPracticeWeakness(data.statsFor('b1', 'q1')),
      PracticeWeaknessType.repeated,
    );
    expect(
      classifyPracticeWeakness(data.statsFor('b1', 'q2')),
      PracticeWeaknessType.regressed,
    );
    expect(
      classifyPracticeWeakness(data.statsFor('b1', 'q3')),
      PracticeWeaknessType.fragile,
    );
    expect(
      classifyPracticeWeakness(data.statsFor('b1', 'q4')),
      PracticeWeaknessType.newWrong,
    );
    expect(
      classifyPracticeWeakness(data.statsFor('b1', 'q5')),
      PracticeWeaknessType.occasional,
    );
    expect(classifyPracticeWeakness(data.statsFor('b1', 'q6')), isNull);
    expect(
      classifyPracticeWeakness(data.statsFor('b1', 'q7')),
      PracticeWeaknessType.fragile,
    );
    expect(classifyPracticeWeakness(data.statsFor('b1', 'q8')), isNull);
  });

  test('薄弱分布按章节过滤且所有题型计数准确', () {
    final data = _data();
    final all = buildPracticeWeaknessSummaries(data.banks.single, data);
    final counts = {for (final item in all) item.type: item.count};
    expect(counts[PracticeWeaknessType.repeated], 1);
    expect(counts[PracticeWeaknessType.regressed], 1);
    expect(counts[PracticeWeaknessType.fragile], 2);
    expect(counts[PracticeWeaknessType.newWrong], 1);
    expect(counts[PracticeWeaknessType.occasional], 1);

    final first = buildPracticeWeaknessSummaries(
      data.banks.single,
      data,
      chapter: '第一章',
    );
    final firstCounts = {for (final item in first) item.type: item.count};
    expect(firstCounts[PracticeWeaknessType.repeated], 1);
    expect(firstCounts[PracticeWeaknessType.regressed], 1);
    expect(firstCounts[PracticeWeaknessType.fragile], 1);
    expect(firstCounts[PracticeWeaknessType.newWrong], 1);
    expect(firstCounts[PracticeWeaknessType.occasional], 0);
  });

  test('按弱点筛选复用同一分类规则且跳过主观题', () {
    final bank = _bank();
    final data = _data();
    expect(
      bank.questions
          .where(
            (q) => matchesPracticeWeakness(
              q,
              data,
              'b1',
              PracticeWeaknessType.fragile,
            ),
          )
          .map((q) => q.id),
      ['q3', 'q7'],
    );
    expect(
      bank.questions.where(
        (q) => matchesPracticeWeakness(
          q,
          data,
          'b1',
          PracticeWeaknessType.repeated,
        ),
      ),
      hasLength(1),
    );
    expect(
      PracticeWeaknessType.fromWire('new_wrong'),
      PracticeWeaknessType.newWrong,
    );
    expect(PracticeWeaknessType.fromWire('unknown'), isNull);
  });
}
