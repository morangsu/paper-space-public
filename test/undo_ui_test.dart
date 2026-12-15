import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 撤销条的可点性（v3.14）。
///
/// 为什么要单独测「能不能点到」：第一版把撤销条浮在卡片**内部**
/// （Stack + Positioned），真机上点了完全没反应——卡片里的滚动区
/// 盖住了它。这类问题单测数据层永远发现不了，必须真的点一次。
void main() {
  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deckId = await db.into(db.decks).insert(DecksCompanion.insert(
          name: '撤销科目',
          createdAt: now,
          configJson: const Value(
            '{"new_per_day":20,"review_per_day":200,"session_cap":20}',
          ),
        ));
    for (var i = 0; i < 3; i++) {
      final noteId = await db.into(db.notes).insert(NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"问题 $i","back":"答案 $i"}',
            source: 'test',
            createdAt: now,
            updatedAt: now,
            uid: Value('undo-ui-$i'),
          ));
      await db.into(db.cards).insert(CardsCompanion.insert(
            noteId: noteId, deckId: deckId, ord: 0, state: 0, due: now));
    }
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'));
    return db;
  }

  testWidgets('评分后出现撤销条，点它能把进度退回', (tester) async {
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
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.go('/review');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // 显示答案 → 评分
    final showAnswer = find.text('显示答案');
    // ignore: avoid_print
    print('DIAG 显示答案数量=${showAnswer.evaluate().length}');
    if (showAnswer.evaluate().isEmpty) {
      // 没开出会话（前置没造好）就跳过，别制造假绿。
      fail('前置失败：复习页没有进入待答状态，这条测试什么都没验到');
    }
    await tester.tap(showAnswer.first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final again = find.text('重来');
    expect(again, findsWidgets, reason: '评分按钮必须出现');
    await tester.tap(again.first);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // v3.17：撤销是「显示答案」右上角的一行小字，不是占位胶囊条。
    final undo = find.text('撤销');
    // ignore: avoid_print
    print('DIAG 撤销条数量=${undo.evaluate().length} '
        '显示答案=${find.text('显示答案').evaluate().length}');
    expect(undo, findsWidgets, reason: '评分后应出现撤销按钮');
    final rect = tester.getRect(undo.first);
    expect(rect.width, greaterThan(0));
    // 小、不起眼：比整宽的「显示答案」小得多。
    final showAnswerBtn = tester.getRect(find.byType(FilledButton).first);
    expect(rect.height, lessThanOrEqualTo(32),
        reason: '撤销是小字按钮，不该是 44dp 高的胶囊条');
    expect(rect.width, lessThanOrEqualTo(90));
    expect(rect.width, lessThan(showAnswerBtn.width / 3),
        reason: '要比占满整宽的显示答案按钮小得多');
    // 位置在「显示答案」上方、右对齐。
    expect(rect.bottom, lessThanOrEqualTo(showAnswerBtn.top + 1),
        reason: '撤销应在显示答案按钮上方');
    expect((rect.right - showAnswerBtn.right).abs(), lessThanOrEqualTo(40),
        reason: '撤销应靠右，在显示答案右上角');

    await tester.tap(undo.first, warnIfMissed: false);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // 撤销后：撤销条消失，且回到「显示答案」状态（卡片退回来了）。
    expect(find.text('撤销'), findsNothing, reason: '撤销条用完就该消失');
    expect(find.text('显示答案'), findsWidgets, reason: '撤销后应回到待答状态');
    // ignore: avoid_print
    print('DIAG 撤销后: 撤销=${find.text('撤销').evaluate().length} '
        '显示答案=${find.text('显示答案').evaluate().length} '
        '评分按钮=${find.text('重来').evaluate().length}');
  });
}
