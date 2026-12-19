import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_session_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeData _data() => PracticeData(
  banks: const [
    PracticeBank(
      id: 'b1',
      title: '测试题库',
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
          chapter: '第二章',
          type: PracticeQuestionType.single,
          stem: '2+2=?',
          options: ['3', '4'],
          correctOptions: [1],
        ),
      ],
    ),
  ],
);

void main() {
  testWidgets('客观题作答后自动判分并记录错题', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(bankId: 'b1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1+1=?'), findsOneWidget);
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('提交答案'));
    await tester.pumpAndSettle();
    expect(find.text('回答错误'), findsOneWidget);
    final data = await store.load();
    expect(data.statsFor('b1', 'q1').wrong, 1);
    expect(data.statsFor('b1', 'q1').lastAnswer, 'A');
    expect(data.activeSession?.answeredIds, contains('q1'));
    expect(data.activeSession?.objectiveWrong, 1);
  });

  testWidgets('提交答案与下一题占用同一个按钮位置，答案显示在下方', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(bankId: 'b1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pump();
    final submit = find.widgetWithText(FilledButton, '提交答案');
    expect(submit, findsOneWidget);
    final before = tester.getRect(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    final next = find.widgetWithText(FilledButton, '下一题');
    expect(next, findsOneWidget);
    final after = tester.getRect(next);
    expect(after.top, moreOrLessEquals(before.top, epsilon: 0.5));
    expect(after.left, moreOrLessEquals(before.left, epsilon: 0.5));
    final answer = find.textContaining('正确答案：');
    expect(answer, findsOneWidget);
    expect(
      tester.getTopLeft(answer).dy,
      greaterThan(after.bottom),
      reason: '答案卡片应位于按钮下方',
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('2+2=?'), findsOneWidget);
  });

  testWidgets('指定 questionIds 时只练这些题并保持给定顺序', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(bankId: 'b1', questionIds: ['q2']),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2+2=?'), findsOneWidget);
    expect(find.text('1+1=?'), findsNothing);
    expect(find.textContaining('第 1 / 1 题'), findsOneWidget);
  });

  testWidgets('断点续刷跳过已答题目，显示下一题', (tester) async {
    final data = _data().copyWith(
      activeSession: const PracticeActiveSession(
        bankId: 'b1',
        questionIds: ['q1', 'q2'],
        index: 0,
        answeredIds: ['q1'],
        objectiveCorrect: 1,
      ),
    );
    final store = MemoryPracticeStore(data);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(bankId: 'b1', resume: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('第 2 / 2 题'), findsOneWidget);
    expect(find.text('2+2=?'), findsOneWidget);
    expect(find.byTooltip('答题卡'), findsOneWidget);
  });
}
