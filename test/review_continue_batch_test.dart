import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

Future<void> _settle(WidgetTester tester, {int times = 8}) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _gradeOne(WidgetTester tester) async {
  expect(find.text('显示答案'), findsWidgets, reason: '应有待答卡片');
  await tester.tap(find.text('显示答案').first);
  await _settle(tester, times: 4);
  expect(find.text('良好'), findsWidgets, reason: '应出现评分按钮');
  await tester.tap(find.text('良好').first);
  await _settle(tester, times: 8);
}

Future<int> _seedDeck(
  AppDatabase db,
  String name, {
  int cards = 0,
  int cap = 2,
}) async {
  final now = DateTime.now().toUtc().millisecondsSinceEpoch;
  final deckId = await db.into(db.decks).insert(DecksCompanion.insert(
        name: name,
        createdAt: now,
        configJson: Value(
          '{"new_per_day":0,"review_per_day":200,"session_cap":$cap}',
        ),
      ));
  for (var i = 0; i < cards; i++) {
    final noteId = await db.into(db.notes).insert(NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{"front":"$name-$i","back":"答 $i"}',
          source: 'test',
          createdAt: now,
          updatedAt: now,
          uid: Value('$name-$i'),
        ));
    await db.into(db.cards).insert(CardsCompanion.insert(
          noteId: noteId,
          deckId: deckId,
          ord: 0,
          state: 2,
          due: now - const Duration(hours: 1).inMilliseconds,
          stability: const Value(5.0),
          difficulty: const Value(5.0),
          lastReview: Value(now - const Duration(days: 1).inMilliseconds),
        ));
  }
  return deckId;
}

Future<void> _boot(WidgetTester tester, AppDatabase db) async {
  tester.view.physicalSize = const Size(360, 800) * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() async => db.close());
  await tester.pumpWidget(ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: const PaperSpaceApp(),
  ));
  await _settle(tester, times: 8);
}

void main() {
  testWidgets('单科复习：有下一批直接续上，无下一批才到结算页', (tester) async {
    final db = AppDatabase.inMemory();
    final deckId = await _seedDeck(db, '连续复习', cards: 5, cap: 2);
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'));
    await _boot(tester, db);
    appRouter.go('/review');
    await _settle(tester, times: 12);

    await _gradeOne(tester);
    await _gradeOne(tester);
    expect(find.text('继续复习'), findsNothing, reason: '有下一批不应跳结算页');
    expect(find.text('显示答案'), findsWidgets, reason: '应直接开始下一批');
    expect(find.text('0 / 2'), findsOneWidget, reason: '下一批进度从 0 开始');
    expect(find.byKey(const ValueKey('review-continued-hint')), findsOneWidget);
    expect(find.text('撤销'), findsNothing, reason: '跨批后不保留上一批的撤销');
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/review');
    var sessions = await db.select(db.reviewSessions).get();
    expect(sessions.where((s) => s.status == 1).length, 1);
    expect(sessions.where((s) => s.status == 0).length, 1);

    await _gradeOne(tester);
    await _gradeOne(tester);
    expect(find.text('显示答案'), findsWidgets, reason: '应继续第三批');
    expect(find.text('0 / 1'), findsOneWidget);
    sessions = await db.select(db.reviewSessions).get();
    expect(sessions.where((s) => s.status == 1).length, 2);
    expect(sessions.where((s) => s.status == 0).length, 1);

    await _gradeOne(tester);
    expect(find.text('继续复习'), findsOneWidget, reason: '无下一批才进结算页');
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/session');
    sessions = await db.select(db.reviewSessions).get();
    expect(sessions.where((s) => s.status == 1).length, 3);
    expect(sessions.where((s) => s.status == 0).length, 0);
    expect((await db.select(db.reviewLogs).get()).length, 5);
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('单科复习：一轮就能做完时仍直接到结算页', (tester) async {
    final db = AppDatabase.inMemory();
    final deckId = await _seedDeck(db, '单轮结束', cards: 2, cap: 20);
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'));
    await _boot(tester, db);
    appRouter.go('/review');
    await _settle(tester, times: 12);
    await _gradeOne(tester);
    await _gradeOne(tester);
    expect(find.text('继续复习'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-continued-hint')), findsNothing);
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/session');
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('混合复习：有下一批直接续上，无下一批才到结算页', (tester) async {
    final db = AppDatabase.inMemory();
    final a = await _seedDeck(db, '混合甲', cards: 4, cap: 2);
    await _seedDeck(db, '混合乙', cards: 4, cap: 2);
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '$a'));
    await _boot(tester, db);
    appRouter.go('/review/mix');
    await _settle(tester, times: 12);

    for (var i = 0; i < 4; i++) {
      await _gradeOne(tester);
    }
    expect(find.text('本轮混合复习结束'), findsNothing, reason: '有下一批不应进结算页');
    expect(find.text('显示答案'), findsWidgets, reason: '应直接开始下一批混合复习');
    expect(find.byKey(const ValueKey('mix-continued-hint')), findsOneWidget);
    expect(find.text('撤销'), findsNothing, reason: '跨批后不保留上一批的撤销');
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/review/mix',
    );
    var sessions = await db.select(db.reviewSessions).get();
    expect(sessions.where((s) => s.status == 1).length, 1);
    expect(sessions.where((s) => s.status == 0).length, 1);

    for (var i = 0; i < 4; i++) {
      await _gradeOne(tester);
    }
    expect(find.text('本轮混合复习结束'), findsOneWidget);
    expect(find.text('回单科复习'), findsOneWidget);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/review/mix/result',
    );
    sessions = await db.select(db.reviewSessions).get();
    expect(sessions.where((s) => s.status == 1).length, 2);
    expect(sessions.where((s) => s.status == 0).length, 0);
    expect((await db.select(db.reviewLogs).get()).length, 8);
    await tester.pump(const Duration(seconds: 11));
  });
}
