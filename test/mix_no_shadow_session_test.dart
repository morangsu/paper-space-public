import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 回归（2026-12-15 平板真机发现）：从总览直接进 /review/mix 时，
/// 挂在 /review 下的父路由 ReviewPage 也会被构建，它的 auto-kick 会在
/// 后台开一个单科会话（实测 V35test 被预留 20 复习 + 19 新卡，
/// 当天进度 0/20 → 1/20）。
///
/// 断言：进混合复习后，库里只应有混合会话（deck_id=NULL），
/// 不能出现单科会话，也不能动该科当天的 reserved_new。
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
              uid: Value('mix-shadow-$d-$i'),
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

  testWidgets('直接进 /review/mix 不会在后台开单科会话', (tester) async {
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
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final sessions = await db
        .customSelect('SELECT id, deck_id, reserved_review, reserved_new FROM review_sessions')
        .get();
    final single = sessions.where((r) => r.read<int?>('deck_id') != null).toList();
    expect(
      single.map((r) => r.data).toList(),
      isEmpty,
      reason: '进混合复习不应偷偷开单科会话（会吃掉该科当天额度）',
    );
    expect(sessions.length, 1, reason: '只该有一个混合会话');
    expect(sessions.single.read<int?>('deck_id'), isNull);

    final counters = await db
        .customSelect('SELECT deck_id, reserved_new FROM daily_counters')
        .get();
    for (final row in counters) {
      expect(row.read<int>('reserved_new'), 0,
          reason: '混合会话默认不占 new 预留；单科 auto-kick 才会占');
    }
  });
}
