import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_session_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';
import 'package:paper_space/features/practice/practice_weakness.dart';

PracticeData _data() => const PracticeData(
  banks: [
    PracticeBank(
      id: 'b1',
      title: '弱点筛选',
      source: '',
      createdAt: 0,
      questions: [
        PracticeQuestion(
          id: 'q1',
          chapter: '第一章',
          type: PracticeQuestionType.single,
          stem: '反复错的题',
          options: ['A', 'B'],
          correctOptions: [1],
        ),
        PracticeQuestion(
          id: 'q2',
          chapter: '第一章',
          type: PracticeQuestionType.single,
          stem: '普通错题',
          options: ['A', 'B'],
          correctOptions: [1],
        ),
      ],
    ),
  ],
  stats: {
    'b1::q1': PracticeQuestionStats(attempts: 3, wrong: 3, lastCorrect: false),
    'b1::q2': PracticeQuestionStats(attempts: 1, wrong: 1, lastCorrect: false),
  },
);

void main() {
  testWidgets('按弱点类型启动练习只包含该类错题', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(
            bankId: 'b1',
            weakness: PracticeWeaknessType.repeated,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('反复错的题'), findsOneWidget);
    expect(find.text('普通错题'), findsNothing);
    expect(find.textContaining('第 1 / 1 题'), findsOneWidget);
  });
}
