import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 中断恢复的**进度显示**（v3.15）。
///
/// 逻辑层已经在 session_resume_test 里验过；这里锁的是「用户看到什么」：
/// 恢复后进度条必须是「本轮 20 张里做到第 2 张」，**不是** 0/18。
///
/// 第一版就是 0/18，看起来像进度被重置——功能其实是对的（队列只剩没做的
/// 18 张），但用户会以为白做了，所以显示必须把已完成的量补回去。
void main() {
  testWidgets('恢复后进度显示为「已做/本轮总数」而不是「0/剩余」', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    final repo = DriftReviewRepository(db);
    final now = DateTime.now().toUtc();
    final nowMs = now.millisecondsSinceEpoch;

    final deckId = await db.into(db.decks).insert(DecksCompanion.insert(
          name: '恢复科目',
          createdAt: nowMs,
          configJson: const Value(
            '{"new_per_day":20,"review_per_day":200,"session_cap":20}',
          ),
        ));
    final cardIds = <int>[];
    for (var i = 0; i < 5; i++) {
      final nid = await db.into(db.notes).insert(NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"问 $i","back":"答 $i"}',
            source: 'test',
            createdAt: nowMs,
            updatedAt: nowMs,
            uid: Value('rp-$i'),
          ));
      cardIds.add(await db.into(db.cards).insert(CardsCompanion.insert(
            noteId: nid,
            deckId: deckId,
            ord: 0,
            state: 2,
            due: nowMs - 3600000,
            stability: const Value(5.0),
            difficulty: const Value(5.0),
          )));
    }
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'));

    // 造一个「已做 2 张、还剩 3 张」的同日会话。
    final s = await repo.startSession(deckId: deckId, now: now);
    expect(s, isNotNull);
    for (final id in cardIds.take(2)) {
      await repo.submitReview(
        sessionId: s!.sessionId,
        cardId: id,
        grade: Grade.good,
        at: now,
        elapsedMs: 1000,
      );
    }
    final resume = await repo.resumableSession(deckId: deckId, now: now);
    expect(resume, isNotNull);
    expect(resume!.total, 5);
    expect(resume.remaining, 3);

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PaperSpaceApp(),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.go('/review');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // 进度文案必须是 2 / 5（已做 2、本轮共 5），不是 0 / 3。
    expect(find.textContaining('2 / 5'), findsWidgets,
        reason: '应显示本轮已做 2 张、共 5 张');
    expect(find.textContaining('0 / 3'), findsNothing,
        reason: '不能显示 0/剩余，那看起来像进度被重置');
  });
}
