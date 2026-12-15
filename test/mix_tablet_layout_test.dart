import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 混合复习页的平板横屏回归（2026-12-15 真机 DBY-W09 1024×640 抓到的两个问题）：
/// 1) 顶栏「停止复习」被固定 64dp 宽挤成两行；
/// 2) 右上角科目胶囊（_DeckTag）压住卡型筛选条的「自定义」胶囊——
///    因为 CardStageHeader 只按飘带宽度让位（72），没算科目胶囊的占位。
void main() {
  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (var d = 0; d < 2; d++) {
      final deckId = await db.into(db.decks).insert(DecksCompanion.insert(
            name: '混合科目 $d',
            createdAt: now,
            configJson: const Value(
              '{"new_per_day":20,"review_per_day":200,"session_cap":20}',
            ),
          ));
      for (var i = 0; i < 2; i++) {
        final noteId = await db.into(db.notes).insert(NotesCompanion.insert(
              deckId: deckId,
              modelType: 'basic',
              fieldsJson: '{"front":"问题 $d-$i","back":"答案 $d-$i"}',
              source: 'test',
              createdAt: now,
              updatedAt: now,
              uid: Value('mix-tablet-$d-$i'),
            ));
        await db.into(db.cards).insert(CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: i,
              state: 2,
              due: now - const Duration(hours: 1).inMilliseconds,
              stability: const Value(5.0),
              difficulty: const Value(5.0),
              lastReview: Value(now - const Duration(days: 1).inMilliseconds),
            ));
      }
    }
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '1'));
    return db;
  }

  Future<void> bootMix(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = await seedDb();
    addTearDown(() async => db.close());

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PaperSpaceApp(),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.go('/review/mix');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('[tablet-1024x640] 混合复习顶栏「停止复习」不折行', (tester) async {
    await bootMix(tester, const Size(1024, 640));
    expect(tester.takeException(), isNull);
    final stop = find.text('停止复习');
    expect(stop, findsWidgets);
    final rect = tester.getRect(stop.first);
    expect(rect.height, lessThanOrEqualTo(24),
        reason: '停止复习被挤成多行：rect=$rect');
  });

  testWidgets('[tablet-1024x640] 混合复习科目胶囊不压住筛选胶囊', (tester) async {
    await bootMix(tester, const Size(1024, 640));
    expect(tester.takeException(), isNull);

    final tagText = find.textContaining('混合科目');
    expect(tagText, findsWidgets, reason: '混合页卡片右上角应有科目胶囊');
    final tagPill = find
        .ancestor(of: tagText.first, matching: find.byType(Container))
        .first;
    final tagRect = tester.getRect(tagPill);

    final chips = find.descendant(
      of: find.byType(Wrap),
      matching: find.byType(InkWell),
    );
    expect(chips, findsWidgets);
    for (var i = 0; i < chips.evaluate().length; i++) {
      final chip = tester.getRect(chips.at(i));
      expect(
        tagRect.overlaps(chip.deflate(0.5)),
        isFalse,
        reason: '科目胶囊 $tagRect 与筛选胶囊 $chip 重叠',
      );
    }
  });
}
