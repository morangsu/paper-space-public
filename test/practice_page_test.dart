import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_bank_page.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeData _data() => PracticeData(
  banks: const [
    PracticeBank(
      id: 'b1',
      title: '测试题库',
      source: 'unit test',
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
      ],
    ),
  ],
);

Widget _wrap(Widget child, MemoryPracticeStore store) => ProviderScope(
  overrides: [practiceStoreProvider.overrideWithValue(store)],
  child: MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: child,
  ),
);

void main() {
  testWidgets('刷题首页显示题库并显示题目数量', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(_wrap(const PracticePage(), store));
    await tester.pumpAndSettle();
    expect(find.text('测试题库'), findsOneWidget);
    expect(find.text('1 题'), findsOneWidget);
    expect(find.text('1 章节'), findsOneWidget);
  });

  testWidgets('题库页显示练习/错题/统计三个页签', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(_wrap(const PracticeBankPage(bankId: 'b1'), store));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tab, '练习'), findsOneWidget);
    expect(find.widgetWithText(Tab, '错题'), findsOneWidget);
    expect(find.widgetWithText(Tab, '统计'), findsOneWidget);
    expect(find.text('开始练习（1 题）'), findsOneWidget);
  });
}
