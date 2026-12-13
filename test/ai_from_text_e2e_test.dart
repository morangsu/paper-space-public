import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_drafts_page.dart';
import 'package:paper_space/features/ai/ai_from_text_page.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/decks/models.dart';

/// 「从文本生成卡」的两段侧链路，分开测，避免跨页 finder 互相干扰：
///   1. 文本页：粘贴 → 解析 → 只产草稿，不写卡片（硬规则）
///   2. 草稿页：勾选 → 入库 → 卡片出现
void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.inMemory();
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
  });
  tearDown(() async => db.close());

  Deck testDeck() => Deck(
    id: 1,
    name: '日语 N2',
    config: DeckConfig.defaults,
    createdAt: DateTime(2026, 1, 1),
  );

  Widget wrap(Widget home) => ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentDeckProvider.overrideWithValue(testDeck()),
    ],
    child: MaterialApp(
      theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
      home: home,
    ),
  );

  testWidgets('文本页：解析出 2 张，只进草稿箱，不写卡片', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const AiFromTextPage()),
        GoRoute(
          path: '/ai/drafts',
          builder: (context, state) => const Text('drafts-route'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentDeckProvider.overrideWithValue(testDeck()),
        ],
        child: MaterialApp.router(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'Q: 线粒体是什么？\nA: 细胞的供能细胞器\nQ: FSRS 是什么？\nA: 间隔重复算法',
    );
    await tester.pumpAndSettle();
    expect(find.text('解析出 2 张卡'), findsOneWidget);

    await tester.tap(find.textContaining('存为草稿'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final drafts = await DriftAiRepository(db).listDrafts();
    expect(drafts, hasLength(2));
    // 硬规则：没有直接生成卡片。
    expect(await db.select(db.cards).get(), isEmpty);
    expect(await db.select(db.notes).get(), isEmpty);
  });

  testWidgets('草稿页：勾选两条后入库，卡片才出现', (tester) async {
    final repo = DriftAiRepository(db);
    await repo.addDraft(front: '线粒体是什么？', back: '细胞的供能细胞器', deckId: 1);
    await repo.addDraft(front: 'FSRS 是什么？', back: '间隔重复算法', deckId: 1);

    await tester.pumpWidget(wrap(const AiDraftsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('线粒体是什么？'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('FSRS 是什么？'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('入库所选（2）'), findsOneWidget);

    await tester.tap(find.textContaining('入库所选'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final cards = await db.select(db.cards).get();
    expect(cards, hasLength(2));
    final notes = await db.select(db.notes).get();
    expect(notes, hasLength(2));
    // 入库后草稿移出待审。
    expect(await repo.listDrafts(), isEmpty);
  });
}
