import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/deck_settings_page.dart';
import 'package:paper_space/features/decks/models.dart';

class _Harness {
  _Harness(this.db, this.repo, this.chineseId, this.mathId, this.algebraId);

  final AppDatabase db;
  final DriftDeckRepository repo;
  final int chineseId;
  final int mathId;
  final int algebraId;
}

Future<_Harness> _pump(WidgetTester tester) async {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  final repo = DriftDeckRepository(db);
  final chinese = await repo.createDeck('语文');
  final math = await repo.createDeck('数学');
  final algebra = await repo.createDeck('代数', parentId: math.id);
  await repo.updateConfig(
    chinese.id,
    DeckConfig.defaults.copyWith(
      desiredRetention: 0.8,
      learningStepsMin: [1, 10],
    ),
  );
  await repo.updateConfig(
    math.id,
    DeckConfig.defaults.copyWith(
      desiredRetention: 0.9,
      learningStepsMin: [2, 15],
    ),
  );
  await repo.updateConfig(
    algebra.id,
    DeckConfig.defaults.copyWith(
      desiredRetention: 0.85,
      learningStepsMin: [3, 20],
    ),
  );
  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  addTearDown(container.dispose);
  await container.read(decksProvider.future);
  final router = GoRouter(
    initialLocation: '/decks',
    routes: [
      GoRoute(
        path: '/decks',
        builder: (context, state) => Scaffold(
          body: Center(
            child: FilledButton(
              key: const ValueKey('open-settings'),
              onPressed: () => context.push('/deck/${chinese.id}/settings'),
              child: const Text('打开设置'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/deck/:id/settings',
        builder: (context, state) =>
            DeckSettingsPage(deckId: int.parse(state.pathParameters['id']!)),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(db, repo, chinese.id, math.id, algebra.id);
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('open-settings')));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  var attempts = 0;
  while (finder.evaluate().isEmpty && attempts < 25) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    attempts++;
  }
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('学习参数页可切换学科并保存到所选学科', (tester) async {
    final h = await _pump(tester);
    await _openSettings(tester);

    expect(find.text('语文'), findsOneWidget);
    expect(find.textContaining('切换科目只修改所选科目的参数'), findsOneWidget);
    expect(find.textContaining('单次会话上限：一轮复习最多取多少张卡'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('deck-settings-subject-switch')),
    );
    await tester.pumpAndSettle();
    expect(find.text('切换科目'), findsOneWidget);
    expect(find.text('数学（全部）'), findsOneWidget);
    await tester.tap(find.text('数学 › 代数'));
    await tester.pumpAndSettle();
    expect(find.text('数学 › 代数'), findsOneWidget);

    final steps = find.byKey(const ValueKey('deck-settings-learning-steps'));
    await _scrollTo(tester, steps);
    await tester.enterText(steps, '4, 6');
    await tester.pump();
    await _scrollTo(tester, find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final decks = await h.repo.listDecks();
    expect(
      decks.firstWhere((d) => d.id == h.chineseId).config.learningStepsMin,
      [1, 10],
    );
    expect(decks.firstWhere((d) => d.id == h.mathId).config.learningStepsMin, [
      2,
      15,
    ]);
    expect(
      decks.firstWhere((d) => d.id == h.algebraId).config.learningStepsMin,
      [4, 6],
    );
  });

  testWidgets('学习参数页切换学科时提示未保存修改', (tester) async {
    final h = await _pump(tester);
    await _openSettings(tester);
    expect(find.text('语文'), findsOneWidget);

    // 拖动目标记忆率滑块制造未保存修改。
    await tester.drag(find.byType(Slider).first, const Offset(50, 0));
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey('deck-settings-subject-switch')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('数学（全部）'));
    await tester.pumpAndSettle();
    expect(find.text('切换科目？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('语文'), findsOneWidget);
    expect(find.text('数学'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('deck-settings-subject-switch')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('数学（全部）'));
    await tester.pumpAndSettle();
    expect(find.text('切换科目？'), findsOneWidget);
    await tester.tap(find.text('放弃修改并切换'));
    await tester.pumpAndSettle();
    expect(find.text('数学'), findsOneWidget);
    expect(find.text('语文'), findsNothing);

    // 没有保存的滑块修改不会写入旧学科。
    final decks = await h.repo.listDecks();
    expect(
      decks.firstWhere((d) => d.id == h.chineseId).config.desiredRetention,
      0.8,
    );
  });
}
