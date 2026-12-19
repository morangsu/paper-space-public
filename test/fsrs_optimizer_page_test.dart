import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs_optimizer.dart';
import 'package:paper_space/features/review/fsrs_optimizer_page.dart';

class _FakeGateway implements FsrsOptimizerGateway {
  _FakeGateway(this.results, {this.errorOnce = false});

  final List<FsrsOptimizerAnalysis> results;
  final bool errorOnce;
  int calls = 0;
  List<int>? lastScopeIds;
  DeckConfig? lastConfig;

  @override
  Future<FsrsOptimizerAnalysis> analyze({
    required int deckId,
    required List<int> scopeIds,
    required DeckConfig config,
    DateTime? now,
  }) async {
    calls++;
    lastScopeIds = scopeIds;
    lastConfig = config;
    if (errorOnce && calls == 1) throw StateError('模拟失败');
    return results[(calls - 1).clamp(0, results.length - 1)];
  }
}

FsrsOptimizerAnalysis _analysis(FsrsOptimizerStatus status) {
  final current = List<double>.of(fsrs.defaultParameters);
  final trained = List<double>.of(current)..[2] = 4.0;
  final improved = status == FsrsOptimizerStatus.improved;
  return FsrsOptimizerAnalysis(
    logCount: 500,
    cardCount: 60,
    itemCount: 450,
    currentIsCustom: false,
    currentParameters: current,
    status: status,
    message: switch (status) {
      FsrsOptimizerStatus.improved =>
        '训练后 log loss 改善 0.20 个百分点，达到应用门槛；请确认预览后再应用。',
      FsrsOptimizerStatus.noImprovement =>
        '训练后 log loss 未达到改善门槛（需降低至少 0.001）；不建议应用。',
      FsrsOptimizerStatus.insufficient => '可用训练样本不足：需要至少 300 个，当前有 40 个。',
    },
    preview: [
      FsrsIntervalPreviewRow(
        label: '重来',
        current: const Duration(minutes: 10),
        trained: status == FsrsOptimizerStatus.insufficient
            ? null
            : const Duration(minutes: 10),
      ),
      FsrsIntervalPreviewRow(
        label: '困难',
        current: const Duration(days: 5),
        trained: status == FsrsOptimizerStatus.insufficient
            ? null
            : const Duration(days: 4),
      ),
      FsrsIntervalPreviewRow(
        label: '良好',
        current: const Duration(days: 8),
        trained: status == FsrsOptimizerStatus.insufficient
            ? null
            : const Duration(days: 7),
      ),
      FsrsIntervalPreviewRow(
        label: '简单',
        current: const Duration(days: 20),
        trained: status == FsrsOptimizerStatus.insufficient
            ? null
            : const Duration(days: 18),
      ),
    ],
    currentLogLoss: status == FsrsOptimizerStatus.insufficient ? null : 0.32,
    currentRmseBins: status == FsrsOptimizerStatus.insufficient ? null : 0.05,
    trainedParameters: status == FsrsOptimizerStatus.insufficient
        ? null
        : trained,
    trainedLogLoss: status == FsrsOptimizerStatus.insufficient
        ? null
        : improved
        ? 0.318
        : 0.322,
    trainedRmseBins: status == FsrsOptimizerStatus.insufficient ? null : 0.049,
    improvement: status == FsrsOptimizerStatus.insufficient
        ? null
        : improved
        ? 0.002
        : -0.002,
    trainMs: status == FsrsOptimizerStatus.insufficient ? null : 21,
  );
}

Future<(AppDatabase, int, int)> _seed() async {
  final db = AppDatabase.inMemory();
  final repo = DriftDeckRepository(db);
  final parent = await repo.createDeck('父牌组');
  final child = await repo.createDeck('子牌组', parentId: parent.id);
  return (db, parent.id, child.id);
}

Widget _launcher(
  int deckId,
  _FakeGateway gateway, {
  ValueChanged<DeckConfig?>? onResult,
}) => MaterialApp(
  theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () async {
            final result = await Navigator.of(context).push<DeckConfig>(
              MaterialPageRoute(
                builder: (_) => FsrsOptimizerPage(deckId: deckId),
              ),
            );
            onResult?.call(result);
          },
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('优化页展示评估/预览，确认后写入牌组并返回新配置', (tester) async {
    final (db, parentId, childId) = await _seed();
    addTearDown(db.close);
    final gateway = _FakeGateway([_analysis(FsrsOptimizerStatus.improved)]);
    DeckConfig? result;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fsrsOptimizerGatewayProvider.overrideWithValue(gateway),
        ],
        child: _launcher(parentId, gateway, onResult: (v) => result = v),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(gateway.lastScopeIds, containsAll([parentId, childId]));
    expect(find.text('父牌组'), findsOneWidget);
    expect(find.textContaining('450'), findsOneWidget);
    expect(find.textContaining('改善 0.20 个百分点'), findsOneWidget);
    expect(find.byKey(const ValueKey('fsrs-trained-params')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fsrs-preview-良好')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('8 天'), findsOneWidget);
    expect(find.text('7 天'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fsrs-apply-button')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('fsrs-apply-button')),
    );
    expect(button.onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('fsrs-apply-button')));
    await tester.pumpAndSettle();
    expect(find.text('应用训练参数？'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fsrs-confirm-apply')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.fsrsParameters![2], closeTo(4.0, 1e-9));
    final saved = (await DriftDeckRepository(
      db,
    ).listDecks()).singleWhere((deck) => deck.id == parentId);
    expect(saved.config.fsrsParameters![2], closeTo(4.0, 1e-9));
  });

  testWidgets('未达门槛时展示评估与预览但应用按钮不可点', (tester) async {
    final (db, parentId, _) = await _seed();
    addTearDown(db.close);
    final gateway = _FakeGateway([
      _analysis(FsrsOptimizerStatus.noImprovement),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fsrsOptimizerGatewayProvider.overrideWithValue(gateway),
        ],
        child: _launcher(parentId, gateway),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未达到改善门槛'), findsOneWidget);
    expect(find.byKey(const ValueKey('fsrs-trained-params')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fsrs-apply-button')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(
      find.byKey(const ValueKey('fsrs-apply-button')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('应用训练参数？'), findsNothing);
    final saved = (await DriftDeckRepository(
      db,
    ).listDecks()).singleWhere((deck) => deck.id == parentId);
    expect(saved.config.fsrsParameters, isNull);
  });

  testWidgets('样本不足时不显示训练参数，重试后恢复', (tester) async {
    final (db, parentId, _) = await _seed();
    addTearDown(db.close);
    final gateway = _FakeGateway([_analysis(FsrsOptimizerStatus.insufficient)]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fsrsOptimizerGatewayProvider.overrideWithValue(gateway),
        ],
        child: _launcher(parentId, gateway),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('可用训练样本不足'), findsOneWidget);
    expect(find.byKey(const ValueKey('fsrs-trained-params')), findsNothing);
    expect(find.text('—'), findsNWidgets(4));
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('fsrs-apply-button')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('加载失败显示错误与重试', (tester) async {
    final (db, parentId, _) = await _seed();
    addTearDown(db.close);
    final gateway = _FakeGateway([
      _analysis(FsrsOptimizerStatus.insufficient),
    ], errorOnce: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fsrsOptimizerGatewayProvider.overrideWithValue(gateway),
        ],
        child: _launcher(parentId, gateway),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('模拟失败'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fsrs-retry')));
    await tester.pumpAndSettle();
    expect(gateway.calls, 2);
    expect(find.byKey(const ValueKey('fsrs-optimizer-status')), findsOneWidget);
  });
}
