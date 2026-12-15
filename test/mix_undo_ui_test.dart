import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 混合复习页的撤销按钮（v3.18）。
///
/// 混合页同样走 submitReview（内部是真正的 FSRS），所以和单科页一样
/// 在「显示答案」右上角出现小字「撤销」，点它能退回上一张卡。
void main() {
  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (var d = 0; d < 2; d++) {
      final deckId = await db.into(db.decks).insert(DecksCompanion.insert(
            name: '混合科目 $d',
            createdAt: now,
            // 模式 B 默认独立上限，这里用求和模式让预留也走计数器。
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
              uid: Value('mix-ui-$d-$i'),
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

  testWidgets('混合复习评分后出现小字撤销，点它退回上一张', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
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

    final showAnswer = find.text('显示答案');
    expect(showAnswer, findsWidgets,
        reason: '前置：混合复习页应进入待答状态（两个科目都有到期卡）');
    await tester.tap(showAnswer.first, warnIfMissed: false);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final again = find.text('重来');
    expect(again, findsWidgets, reason: '评分按钮必须出现');
    await tester.tap(again.first, warnIfMissed: false);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // 混合页的撤销按钮 key 是 mix-undo，小字、在显示答案按钮上方。
    final undo = find.byKey(const ValueKey('mix-undo'));
    expect(undo, findsOneWidget, reason: '混合页评分后应出现撤销按钮');
    final rect = tester.getRect(undo);
    expect(rect.height, lessThanOrEqualTo(32));
    expect(rect.width, lessThanOrEqualTo(90));
    final showAnswerBtn = tester.getRect(find.byType(FilledButton).first);
    expect(rect.bottom, lessThanOrEqualTo(showAnswerBtn.top + 1));
    expect((rect.right - showAnswerBtn.right).abs(), lessThanOrEqualTo(40));

    await tester.tap(undo, warnIfMissed: false);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byKey(const ValueKey('mix-undo')), findsNothing,
        reason: '撤销用完消失');
    expect(find.text('显示答案'), findsWidgets, reason: '应退回待答状态');
  });
}
