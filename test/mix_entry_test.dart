import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/review/mix_entry.dart';

/// 契约 §2.2：混合复习入口**只在 ≥2 个科目有到期卡时出现**。
///
/// 这一条容易做错成「禁用灰按钮」——灰按钮会让人反复点、以为坏了。
/// 条件不成立时整块就不该出现在布局里。
void main() {
  late AppDatabase db;
  final now = DateTime.now();

  setUp(() {
    db = AppDatabase.inMemory();
  });
  tearDown(() async => db.close());

  Future<int> newDeck(String name) => db
      .into(db.decks)
      .insert(DecksCompanion.insert(name: name, createdAt: 1000));

  Future<void> addCard(int deckId, {required bool due}) async {
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"f","back":"b"}',
            source: 'test',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 2,
            due: due
                ? now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch
                : now.add(const Duration(days: 3)).millisecondsSinceEpoch,
            stability: const Value(5.0),
            difficulty: const Value(5.0),
          ),
        );
  }

  Widget wrap(Widget child) => ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp(
      theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('只有 1 个科目有到期卡：入口整块不渲染', (tester) async {
    final d1 = await newDeck('唯一');
    await addCard(d1, due: true);

    await tester.pumpWidget(wrap(const MixEntry()));
    await tester.pumpAndSettle();

    expect(find.textContaining('混合复习'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('0 个科目有到期卡：入口也不渲染', (tester) async {
    final d1 = await newDeck('甲');
    final d2 = await newDeck('乙');
    await addCard(d1, due: false);
    await addCard(d2, due: false);

    await tester.pumpWidget(wrap(const MixEntry()));
    await tester.pumpAndSettle();

    expect(find.textContaining('混合复习'), findsNothing);
  });

  testWidgets('≥2 个科目有到期卡：出现「混合复习（2 科目）」', (tester) async {
    final d1 = await newDeck('甲');
    final d2 = await newDeck('乙');
    await addCard(d1, due: true);
    await addCard(d2, due: true);

    await tester.pumpWidget(wrap(const MixEntry()));
    await tester.pumpAndSettle();

    expect(find.text('混合复习（2 科目）'), findsOneWidget);
  });

  testWidgets('同一科目多张到期卡不算多科目', (tester) async {
    final d1 = await newDeck('唯一');
    await addCard(d1, due: true);
    await addCard(d1, due: true);

    await tester.pumpWidget(wrap(const MixEntry()));
    await tester.pumpAndSettle();

    expect(find.textContaining('混合复习'), findsNothing);
  });

  testWidgets('点入口跳到 /review/mix', (tester) async {
    final d1 = await newDeck('甲');
    final d2 = await newDeck('乙');
    await addCard(d1, due: true);
    await addCard(d2, due: true);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: MixEntry()),
        ),
        GoRoute(
          path: '/review/mix',
          builder: (context, state) => const Scaffold(body: Text('混合复习页')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('混合复习（2 科目）'));
    await tester.pumpAndSettle();

    expect(find.text('混合复习页'), findsOneWidget);
  });
}
