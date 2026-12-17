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
