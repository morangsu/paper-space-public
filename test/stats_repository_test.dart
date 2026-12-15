import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/format.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/stats/stats_repository.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late DriftStatsRepository stats;
  late DriftDeckRepository decks;
  late int deckId;
  late DateTime todayDate;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    decks = DriftDeckRepository(db);
    stats = DriftStatsRepository(db);
    deckId = (await decks.createDeck('统计科目')).id;
    final now = DateTime.now();
    todayDate = DateTime(now.year, now.month, now.day);
  });

  tearDown(() async => db.close());

  Future<void> addLog({required int cardId, required DateTime day, required int grade}) {
    return db.into(db.reviewLogs).insert(ReviewLogsCompanion.insert(
      cardId: Value(cardId),
      grade: grade,
      reviewedAt: day.millisecondsSinceEpoch,
      reviewedLocalDate: localDateKey(day),
      fsrsVersion: '6',
      stateBefore: 2,
      stateAfter: 2,
      elapsedMs: 1000,
      elapsedDays: 0,
      stabilityAfter: 1,
      difficultyAfter: 1,
    ));
  }

  test('今日计数 / 近 30 天分档 / 连续天数 / 到期 / 状态分布', () async {
    final card1 = await cards.createBasicCard(deckId: deckId, front: 'a', back: 'b');
    final card2 = await cards.createBasicCard(deckId: deckId, front: 'c', back: 'd');
    final card3 = await cards.createBasicCard(deckId: deckId, front: 'e', back: 'f');
    await cards.softDeleteCard(card3);

    await db.into(db.dailyCounters).insert(DailyCountersCompanion.insert(
      dateLocal: localDateKey(todayDate),
      deckId: deckId,
      newCount: const Value(2),
      reviewCount: const Value(5),
    ));

    await db.customStatement('UPDATE cards SET state = 2 WHERE id = ?', [card1]);
    await (db.update(db.cards)..where((t) => t.id.equals(card1))).write(
      CardsCompanion(due: Value(todayDate.toUtc().millisecondsSinceEpoch)),
    );
    await (db.update(db.cards)..where((t) => t.id.equals(card2))).write(
      CardsCompanion(due: Value(todayDate.add(const Duration(days: 2)).toUtc().millisecondsSinceEpoch)),
    );

    await addLog(cardId: card1, day: todayDate, grade: 3);
    await addLog(cardId: card1, day: todayDate, grade: 3);
    await addLog(cardId: card1, day: todayDate, grade: 1);
    await addLog(cardId: card1, day: todayDate.subtract(const Duration(days: 1)), grade: 4);
    await addLog(cardId: card1, day: todayDate.subtract(const Duration(days: 2)), grade: 2);

    final snapshot = await stats.load(deckId: deckId, now: todayDate);
    expect(snapshot.label, '统计科目');
    expect(snapshot.todayNew, 2);
    expect(snapshot.todayReview, 5);
    expect(snapshot.newLimit, 20);
    expect(snapshot.reviewLimit, 200);
    expect(snapshot.streak, 3);

    expect(snapshot.days.length, 30);
    expect(localDateKey(snapshot.days.last.localDate), localDateKey(todayDate));
    expect(snapshot.days.last.again, 1);
    expect(snapshot.days.last.good, 2);
    expect(snapshot.days[28].easy, 1);
    expect(snapshot.days[27].hard, 1);
    expect(snapshot.reviewTotal30, 5);
    expect(snapshot.retention30, closeTo(0.8, 1e-9));

    expect(snapshot.dueNext7.length, 7);
    expect(snapshot.dueNext7[0].count, 1);
    expect(snapshot.dueNext7[2].count, 1);
    expect(snapshot.dueNext7[1].count, 0);

    expect(snapshot.total, 2);
    expect(snapshot.reviewCards, 1);
    expect(snapshot.newCards, 1);
  });

  test('全部科目：合并计数，限额不可加总所以为 null', () async {
    final card1 = await cards.createBasicCard(deckId: deckId, front: 'a', back: 'b');
    final deck2 = (await decks.createDeck('第二个科目')).id;
    await cards.createBasicCard(deckId: deck2, front: 'c', back: 'd');

    await db.into(db.dailyCounters).insert(DailyCountersCompanion.insert(
      dateLocal: localDateKey(todayDate),
      deckId: deckId,
      newCount: const Value(1),
      reviewCount: const Value(2),
    ));
    await db.into(db.dailyCounters).insert(DailyCountersCompanion.insert(
      dateLocal: localDateKey(todayDate),
      deckId: deck2,
      newCount: const Value(3),
      reviewCount: const Value(4),
    ));
    await addLog(cardId: card1, day: todayDate, grade: 3);

    final snapshot = await stats.load(deckId: null, now: todayDate);
    expect(snapshot.label, '全部科目');
    expect(snapshot.newLimit, isNull);
    expect(snapshot.reviewLimit, isNull);
    expect(snapshot.todayNew, 4);
    expect(snapshot.todayReview, 6);
    expect(snapshot.total, 2);
    expect(snapshot.days.last.good, 1);
  });

  test('没有复习记录时：正确率为 null、连续天数为 0', () async {
    await cards.createBasicCard(deckId: deckId, front: 'a', back: 'b');
    final snapshot = await stats.load(deckId: deckId, now: todayDate);
    expect(snapshot.retention30, isNull);
    expect(snapshot.streak, 0);
    expect(snapshot.reviewTotal30, 0);
    expect(snapshot.todayReview, 0);
    expect(snapshot.newLimit, 20);
  });

  test('热力图：固定 35 格、周一在首列、两端补空', () async {
    await cards.createBasicCard(deckId: deckId, front: 'a', back: 'b');
    final snapshot = await stats.load(deckId: deckId, now: todayDate);
    expect(snapshot.heatDays.length, 35);
    // 今天必须在「最后一行 + 今天所在星期」那一格：7 列从周一起，所以列号 = weekday-1。
    final todayIndex = 28 + (todayDate.weekday - 1);
    final todayCell = snapshot.heatDays[todayIndex];
    expect(todayCell != null, isTrue);
    expect(localDateKey(todayCell!.localDate), localDateKey(todayDate));
    // 今天之后的格子（未来）必须为 null，不能有数据。
    for (var i = todayIndex + 1; i < 35; i++) {
      expect(snapshot.heatDays[i] == null, isTrue, reason: '未来格子 $i 必须是空');
    }
    // 每个非空格子的列号必须等于它自己的星期（周一在第 0 列）。
    for (var i = 0; i < 35; i++) {
      final cell = snapshot.heatDays[i];
      if (cell == null) continue;
      expect(cell.localDate.weekday - 1, i % 7, reason: '格子 $i 列号错位');
      expect(i <= todayIndex, isTrue, reason: '格子 $i 不该在今天之后还有数据');
    }
  });

  test('逾期的卡计入今天到期（dueNext7[0]），未来天数不受影响', () async {
    final overdue = await cards.createBasicCard(deckId: deckId, front: '逾期', back: 'a');
    final todayDue = await cards.createBasicCard(deckId: deckId, front: '今天', back: 'b');
    final future = await cards.createBasicCard(deckId: deckId, front: '明天', back: 'c');
    await (db.update(db.cards)..where((t) => t.id.equals(overdue))).write(
      CardsCompanion(due: Value(todayDate.subtract(const Duration(days: 1)).toUtc().millisecondsSinceEpoch)),
    );
    await (db.update(db.cards)..where((t) => t.id.equals(todayDue))).write(
      CardsCompanion(due: Value(todayDate.toUtc().millisecondsSinceEpoch)),
    );
    await (db.update(db.cards)..where((t) => t.id.equals(future))).write(
      CardsCompanion(due: Value(todayDate.add(const Duration(days: 1)).toUtc().millisecondsSinceEpoch)),
    );

    final snapshot = await stats.load(deckId: deckId, now: todayDate.add(const Duration(hours: 9)));
    expect(snapshot.dueNext7[0].count, 2, reason: '逾期 1 张 + 今天 1 张都要算今天到期');
    expect(snapshot.dueNext7[1].count, 1);
    expect(snapshot.dueNext7.length, 7);
  });

  test('各科待复习：按今天到期数排序，软删科目不计', () async {
    final deck2 = (await decks.createDeck('第二个科目')).id;
    final c1 = await cards.createBasicCard(deckId: deckId, front: 'a', back: 'b');
    final c2 = await cards.createBasicCard(deckId: deck2, front: 'c', back: 'd');
    final c3 = await cards.createBasicCard(deckId: deck2, front: 'e', back: 'f');
    for (final id in [c1, c2, c3]) {
      await (db.update(db.cards)..where((t) => t.id.equals(id))).write(
        CardsCompanion(due: Value(todayDate.toUtc().millisecondsSinceEpoch)),
      );
    }
    final gone = (await decks.createDeck('已删科目')).id;
    await (db.update(db.decks)..where((t) => t.id.equals(gone))).write(
      DecksCompanion(deletedAt: Value(todayDate.millisecondsSinceEpoch)),
    );

    final rows = await stats.dueByDeck(now: todayDate);
    expect(rows.length, 2);
    expect(rows.first.name, '第二个科目');
    expect(rows.first.count, 2);
    expect(rows.last.count, 1);
    expect(rows.any((r) => r.name == '已删科目'), isFalse);
  });
}