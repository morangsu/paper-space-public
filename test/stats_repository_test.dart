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
}