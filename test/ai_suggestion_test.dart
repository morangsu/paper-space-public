import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/ai_suggestion.dart';
import 'package:paper_space/features/stats/stats_repository.dart';

StatsSnapshot _snap({
  int todayTotal = 0,
  int again = 0,
  int streak = 0,
  int learning = 0,
  int relearning = 0,
  int newCards = 0,
  List<int> due = const [0, 0, 0, 0, 0, 0, 0],
}) {
  final today = DateTime.now();
  return StatsSnapshot(
    label: '测试',
    newLimit: 20,
    reviewLimit: 200,
    todayNew: 0,
    todayReview: 0,
    streak: streak,
    total: 100,
    newCards: newCards,
    learning: learning,
    reviewCards: 0,
    relearning: relearning,
    days: [
      DayStat(
        localDate: today,
        again: again,
        hard: 0,
        good: todayTotal - again,
        easy: 0,
      ),
    ],
    dueNext7: [
      for (var i = 0; i < due.length; i++)
        DayDue(
          localDate: today.add(Duration(days: i)),
          count: due[i],
        ),
    ],
    heatDays: const [],
  );
}

void main() {
  test('有重学卡时优先清重学', () {
    final s = buildAiSuggestion(
      data: _snap(relearning: 3, learning: 5, streak: 10),
      dueToday: 20,
    );
    expect(s.headline, contains('重学'));
    expect(s.actionLocation, '/review');
  });

  test('连续天数将断时优先保连续', () {
    final s = buildAiSuggestion(
      data: _snap(streak: 7, learning: 5),
      dueToday: 20,
    );
    expect(s.headline, contains('连续 7 天'));
  });

  test('有学习中卡时提醒它们最容易忘', () {
    final s = buildAiSuggestion(data: _snap(learning: 4), dueToday: 5);
    expect(s.headline, contains('学习中'));
  });

  test('未来 3 天堆压超过今天两倍时提示摊平', () {
    final s = buildAiSuggestion(
      data: _snap(due: [5, 20, 15, 10, 0, 0, 0]),
      dueToday: 5,
    );
    expect(s.headline, contains('未来 3 天'));
  });

  test('今天有余量且新卡多时建议学新卡', () {
    final s = buildAiSuggestion(
      data: _snap(newCards: 30, due: [3, 1, 0, 0, 0, 0, 0]),
      dueToday: 3,
    );
    expect(s.headline, contains('新卡'));
  });

  test('正确率偏低且样本足够时提示', () {
    final s = buildAiSuggestion(
      data: _snap(todayTotal: 10, again: 5, due: [8, 0, 0, 0, 0, 0, 0]),
      dueToday: 8,
    );
    expect(s.headline, contains('正确率'));
  });

  test('样本太小不拿正确率下结论', () {
    final s = buildAiSuggestion(
      data: _snap(todayTotal: 3, again: 3, due: [8, 0, 0, 0, 0, 0, 0]),
      dueToday: 8,
    );
    expect(s.headline, isNot(contains('正确率')));
  });

  test('一切平稳时给正向确认', () {
    final s = buildAiSuggestion(
      data: _snap(todayTotal: 10, again: 1, due: [8, 0, 0, 0, 0, 0, 0]),
      dueToday: 8,
    );
    expect(s.headline, contains('节奏正常'));
  });

  test('今天没有待办时不给动作按钮', () {
    final s = buildAiSuggestion(
      data: _snap(due: [0, 0, 0, 0, 0, 0, 0]),
      dueToday: 0,
    );
    expect(s.actionLabel, isNull);
  });
}
