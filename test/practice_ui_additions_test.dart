import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/import/import_page.dart';
import 'package:paper_space/features/practice/practice_bank_page.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_store.dart';

class _FakeDecksController extends DecksController {
  _FakeDecksController(this.decks);
  final List<Deck> decks;

  @override
  Future<List<Deck>> build() async => decks;
}

Deck _deck(int id, String name, {int? parentId}) => Deck(
      id: id,
      name: name,
      parentId: parentId,
      config: DeckConfig.defaults,
      createdAt: DateTime(2026, 1, id),
    );

const _mixedBank = PracticeBank(
  id: 'b1',
  title: '混合题库',
  source: '',
  createdAt: 0,
  questions: [
    PracticeQuestion(
      id: 'q1',
      chapter: '第一章',
      type: PracticeQuestionType.single,
      stem: '单选一',
      options: ['A', 'B'],
      correctOptions: [0],
    ),
    PracticeQuestion(
      id: 'fill1',
      chapter: '第一章',
      type: PracticeQuestionType.fill,
      stem: '填空一',
      blanks: [
        ['x'],
      ],
    ),
    PracticeQuestion(
      id: 'subj1',
      chapter: '第一章',
      type: PracticeQuestionType.subjective,
      stem: '主观一',
      referenceAnswer: '参考',
      scoringPoints: ['要点'],
    ),
  ],
);

Widget _wrapBank(MemoryPracticeStore store) => ProviderScope(
      overrides: [practiceStoreProvider.overrideWithValue(store)],
      child: MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const PracticeBankPage(bankId: 'b1'),
      ),
    );

void main() {
  testWidgets('导入页列出全部科目并可切换目标科目', (tester) async {
    final decks = [_deck(1, '日语'), _deck(2, '语法', parentId: 1)];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          decksProvider.overrideWith(() => _FakeDecksController(decks)),
          currentDeckProvider.overrideWithValue(decks.first),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('导入到「日语」'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-target-deck')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日语 › 语法').last);
    await tester.pumpAndSettle();
    expect(find.text('导入到「日语 › 语法」'), findsOneWidget);
  });

  testWidgets('刷题页可按题型筛选，右上角按钮选择 AI 判分题且开始练习不弹窗', (tester) async {
    final store = MemoryPracticeStore(const PracticeData(banks: [_mixedBank]));
    final router = GoRouter(
      initialLocation: '/practice/bank/b1',
      routes: [
        GoRoute(
          path: '/practice/bank/:id',
          builder: (context, state) => const PracticeBankPage(bankId: 'b1'),
        ),
        GoRoute(
          path: '/practice/session/:id',
          builder: (context, state) => Scaffold(
            body: Text(
              'SESSION_AI=${state.uri.queryParameters['ai'] ?? 'NONE'}',
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp.router(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('开始练习（3 题）'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practice-type-fill')));
    await tester.pumpAndSettle();
    expect(find.text('开始练习（2 题）'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practice-type-fill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-ai-select-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-ai-picker')), findsOneWidget);
    final fillTile = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('practice-ai-pick-fill1')),
    );
    final subjTile = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('practice-ai-pick-subj1')),
    );
    expect(fillTile.value, isFalse);
    expect(subjTile.value, isTrue);
    await tester.tap(find.byKey(const ValueKey('practice-ai-pick-fill1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('practice-ai-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-ai-picker')), findsNothing);

    await tester.tap(find.text('开始练习（3 题）'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-ai-picker')), findsNothing);
    expect(find.text('SESSION_AI=fill1,subj1'), findsOneWidget);
  });

  testWidgets('主观错题显示建议移出并可一键移出已达标题目', (tester) async {
    final store = MemoryPracticeStore(
      const PracticeData(
        banks: [_mixedBank],
        stats: {
          'b1::subj1': PracticeQuestionStats(
            subjectiveAttempts: 2,
            subjectiveScoreSum: 13,
            subjectiveMaxSum: 20,
            subjectiveWrong: true,
            lastSubjectiveScore: 8,
            lastSubjectiveMax: 10,
            lastSubjectiveAt: 2000,
            lastSubjectiveAnswer: '我的回答',
            lastSubjectiveFeedback: '不错',
            lastSubjectiveSource: 'ai',
          ),
          'b1::fill1': PracticeQuestionStats(
            subjectiveAttempts: 1,
            subjectiveScoreSum: 3,
            subjectiveMaxSum: 10,
            subjectiveWrong: true,
            lastSubjectiveScore: 3,
            lastSubjectiveMax: 10,
            lastSubjectiveAt: 1000,
            lastSubjectiveSource: 'ai',
          ),
        },
      ),
    );
    await tester.pumpWidget(_wrapBank(store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, '错题'));
    await tester.pumpAndSettle();
    expect(find.textContaining('最近 8.0 / 10.0'), findsOneWidget);
    expect(find.text('最新得分已达到 60%，建议手动移出错题本'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('practice-wrong-clear-qualified')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('practice-wrong-select-mode')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('practice-wrong-clear-qualified')),
    );
    await tester.pumpAndSettle();
    final data = await store.load();
    expect(data.statsFor('b1', 'subj1').wrongCleared, isTrue);
    expect(data.statsFor('b1', 'fill1').wrongCleared, isFalse);

    await tester.tap(find.byKey(const ValueKey('practice-wrong-select-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester
        .tap(find.byKey(const ValueKey('practice-wrong-clear-selected')));
    await tester.pumpAndSettle();
    final afterSelected = await store.load();
    expect(afterSelected.statsFor('b1', 'fill1').wrongCleared, isTrue);
  });
}
