import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/deck_settings_page.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs_optimizer.dart';
import 'package:paper_space/features/review/fsrs_optimizer_page.dart';
import 'package:paper_space/features/review/fsrs_parameters.dart';
import 'package:paper_space/features/review/review_input_mode.dart';

class _FakeGateway implements FsrsOptimizerGateway {
  _FakeGateway(this.analysis);
  final FsrsOptimizerAnalysis analysis;
  int calls = 0;
  List<int>? scopeIds;

  @override
  Future<FsrsOptimizerAnalysis> analyze({
    required int deckId,
    required List<int> scopeIds,
    required DeckConfig config,
    DateTime? now,
  }) async {
    calls++;
    this.scopeIds = scopeIds;
    return analysis;
  }
}

FsrsOptimizerAnalysis _improved() {
  final current = List<double>.of(fsrs.defaultParameters);
  final trained = List<double>.of(current)..[2] = 4.0;
  return FsrsOptimizerAnalysis(
    logCount: 500,
    cardCount: 60,
    itemCount: 450,
    currentIsCustom: false,
    currentParameters: current,
    status: FsrsOptimizerStatus.improved,
    message: '训练后 log loss 改善 0.20 个百分点，达到应用门槛；请确认预览后再应用。',
    preview: const [
      FsrsIntervalPreviewRow(
        label: '重来',
        current: Duration(minutes: 10),
        trained: Duration(minutes: 10),
      ),
      FsrsIntervalPreviewRow(
        label: '困难',
        current: Duration(days: 5),
        trained: Duration(days: 4),
      ),
      FsrsIntervalPreviewRow(
        label: '良好',
        current: Duration(days: 8),
        trained: Duration(days: 7),
      ),
      FsrsIntervalPreviewRow(
        label: '简单',
        current: Duration(days: 20),
        trained: Duration(days: 18),
      ),
    ],
    currentLogLoss: 0.32,
    currentRmseBins: 0.05,
    trainedParameters: trained,
    trainedLogLoss: 0.318,
    trainedRmseBins: 0.049,
    improvement: 0.002,
    trainMs: 21,
  );
}

class _FlowHarness {
  _FlowHarness(this.db, this.deckId);

  final AppDatabase db;
  final int deckId;
}

Future<_FlowHarness> _harness(
  WidgetTester tester, {
  required FsrsOptimizerGateway gateway,
  bool ttsEnabled = false,
}) async {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  if (ttsEnabled) {
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'tts_enabled', value: 'true'),
        );
  }
  final repo = DriftDeckRepository(db);
  final deck = await repo.createDeck('设置测试牌组');
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      fsrsOptimizerGatewayProvider.overrideWithValue(gateway),
    ],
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
              onPressed: () => context.push('/deck/${deck.id}/settings'),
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
      GoRoute(
        path: '/deck/:id/fsrs',
        builder: (context, state) {
          final extra = state.extra;
          return FsrsOptimizerPage(
            deckId: int.parse(state.pathParameters['id']!),
            initialConfig: extra is DeckConfig ? extra : null,
          );
        },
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
  return _FlowHarness(db, deck.id);
}

Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  double delta = 200,
}) async {
  var attempts = 0;
  while (finder.evaluate().isEmpty && attempts < 25) {
    await tester.drag(find.byType(ListView).last, Offset(0, -delta));
    await tester.pumpAndSettle();
    attempts++;
  }
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('学习参数页：导入权重校验/成功、复制、保存，以及恢复默认', (tester) async {
    final gateway = _FakeGateway(_improved());
    final h = await _harness(tester, gateway: gateway);
    final custom = List<double>.of(fsrs.defaultParameters)..[2] = 4.2;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('deck-fsrs-weights-card')),
    );
    expect(find.text('当前：默认 FSRS-6 权重'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const ValueKey('fsrs-import-button')));
    await tester.tap(find.byKey(const ValueKey('fsrs-import-button')));
    await tester.pumpAndSettle();
    expect(find.text('导入 FSRS 权重'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('fsrs-weights-input')),
      '1, 2, 3',
    );
    await tester.tap(find.byKey(const ValueKey('fsrs-weights-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fsrs-weights-error')), findsOneWidget);
    expect(find.textContaining('21'), findsWidgets);
    await tester.enterText(
      find.byKey(const ValueKey('fsrs-weights-input')),
      encodeFsrsParameters(custom),
    );
    await tester.tap(find.byKey(const ValueKey('fsrs-weights-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('当前：自定义 FSRS-6 权重（21 个）'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const ValueKey('fsrs-copy-button')));
    await tester.tap(find.byKey(const ValueKey('fsrs-copy-button')));
    await tester.pumpAndSettle();
    expect(copied, encodeFsrsParameters(custom));

    await _scrollTo(tester, find.text('保存'), delta: 300);
    ScaffoldMessenger.of(tester.element(find.byType(DeckSettingsPage)))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('打开设置'), findsOneWidget);
    var saved = (await DriftDeckRepository(
      h.db,
    ).listDecks()).singleWhere((deck) => deck.id == h.deckId);
    expect(saved.config.fsrsParameters, custom);

    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('deck-fsrs-weights-card')),
    );
    expect(find.text('当前：自定义 FSRS-6 权重（21 个）'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const ValueKey('fsrs-reset-button')));
    await tester.tap(find.byKey(const ValueKey('fsrs-reset-button')));
    await tester.pumpAndSettle();
    expect(find.text('当前：默认 FSRS-6 权重'), findsOneWidget);
    await _scrollTo(tester, find.text('保存'), delta: 300);
    ScaffoldMessenger.of(tester.element(find.byType(DeckSettingsPage)))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    saved = (await DriftDeckRepository(
      h.db,
    ).listDecks()).singleWhere((deck) => deck.id == h.deckId);
    expect(saved.config.fsrsParameters, isNull);
  });

  testWidgets('从学习参数进入实验优化页，确认应用后返回并可撤销', (tester) async {
    final gateway = _FakeGateway(_improved());
    final h = await _harness(tester, gateway: gateway);
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const ValueKey('fsrs-optimizer-entry')));
    await tester.tap(find.byKey(const ValueKey('fsrs-optimizer-entry')));
    await tester.pumpAndSettle();
    expect(gateway.calls, 1);
    expect(gateway.scopeIds, [h.deckId]);
    expect(find.text('FSRS 参数优化'), findsOneWidget);
    expect(find.textContaining('改善 0.20 个百分点'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const ValueKey('fsrs-apply-button')));
    await tester.tap(find.byKey(const ValueKey('fsrs-apply-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fsrs-confirm-apply')));
    await tester.pumpAndSettle();

    expect(find.text('学习参数'), findsOneWidget);
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('deck-fsrs-weights-card')),
    );
    expect(find.text('当前：自定义 FSRS-6 权重（21 个）'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const ValueKey('fsrs-undo-apply')));
    expect(find.byKey(const ValueKey('fsrs-undo-apply')), findsOneWidget);
    var saved = (await DriftDeckRepository(
      h.db,
    ).listDecks()).singleWhere((deck) => deck.id == h.deckId);
    expect(saved.config.fsrsParameters![2], closeTo(4.0, 1e-9));

    await tester.tap(find.byKey(const ValueKey('fsrs-undo-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fsrs-undo-apply')), findsNothing);
    saved = (await DriftDeckRepository(
      h.db,
    ).listDecks()).singleWhere((deck) => deck.id == h.deckId);
    expect(saved.config.fsrsParameters, isNull);
  });

  testWidgets('学习参数页：按科目选择听写模式并保存', (tester) async {
    final gateway = _FakeGateway(_improved());
    final h = await _harness(tester, gateway: gateway, ttsEnabled: true);
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();

    final listening = find.byKey(const ValueKey('deck-review-mode-listening'));
    await _scrollTo(tester, listening);
    await tester.tap(listening);
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('保存'), delta: 300);
    ScaffoldMessenger.of(tester.element(find.byType(DeckSettingsPage)))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final saved = (await DriftDeckRepository(
      h.db,
    ).listDecks()).singleWhere((deck) => deck.id == h.deckId);
    expect(saved.config.reviewInputMode, ReviewInputMode.listening);
  });
}
