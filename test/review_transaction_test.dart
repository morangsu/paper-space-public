import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

void main() {
  late AppDatabase db;
  late DriftDeckRepository decks;
  late DriftCardRepository cards;
  late DriftReviewRepository reviews;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    decks = DriftDeckRepository(db);
    cards = DriftCardRepository(db);
    reviews = DriftReviewRepository(db);
    final deck = await decks.createDeck(
      '测试科目',
      config: const DeckConfig(newPerDay: 5, reviewPerDay: 10, sessionCap: 4),
    );
    deckId = deck.id;
    for (var i = 0; i < 8; i++) {
      await cards.createBasicCard(deckId: deckId, front: '问题 $i', back: '答案 $i');
    }
  });

  tearDown(() async {
    await db.close();
  });

  test('取卡：按 sessionCap 与总闸预留', () async {
    final now = DateTime.now().toUtc();
    final session = await reviews.startSession(deckId: deckId, now: now);
    expect(session, isNotNull);
    expect(session!.total, 4); // sessionCap=4
    expect(session.reservedNew, 4); // 全是新卡
    final quota = await reviews.quota(deckId: deckId, now: now);
    expect(quota.reservedReview, 4);
    expect(quota.reservedNew, 4);
    expect(quota.reviewRemaining, 10 - 4);
  });

  test('评分：计数器转已提交、写日志、更新卡片', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    final cardId = session.cardIds.first;

    final outcome = await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: now,
      elapsedMs: 1200,
    );
    expect(outcome.wasNew, isTrue);

    final quota = await reviews.quota(deckId: deckId, now: now);
    expect(quota.reviewCount, 1);
    expect(quota.newCount, 1);
    expect(quota.reservedReview, 3);
    expect(quota.reservedNew, 3);

    final card = await cards.findCard(cardId);
    expect(card!.state, isNot(CardState.newCard));
    expect(card.reps, 1);
    expect(card.stability, greaterThan(0));
    expect(card.difficulty, greaterThanOrEqualTo(1));

    final logs = await db.select(db.reviewLogs).get();
    expect(logs.length, 1);
    expect(logs.first.cardId, cardId);
    expect(logs.first.grade, 3);
    expect(logs.first.stateBefore, 0);
    expect(logs.first.stabilityAfter, greaterThan(0));
  });

  test('正常结束：归还未消耗预留，计数器干净归零', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: session.cardIds.first,
      grade: Grade.again,
      at: now,
      elapsedMs: 800,
    );
    await reviews.finishSession(sessionId: session.sessionId, now: now);

    final quota = await reviews.quota(deckId: deckId, now: now);
    expect(quota.reservedReview, 0);
    expect(quota.reservedNew, 0);
    expect(quota.reviewCount, 1);
    expect(quota.newCount, 1);
  });

  test('结束会话幂等：重复调用不重复归还', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    await reviews.finishSession(sessionId: session.sessionId, now: now);
    await reviews.finishSession(sessionId: session.sessionId, now: now);
    final quota = await reviews.quota(deckId: deckId, now: now);
    expect(quota.reservedReview, 0);
    expect(quota.reviewCount, 0);
  });

  test('租约超时扫描归还预留并置 expired', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    final expired = await reviews.expireStaleSessions(
      now: now.add(const Duration(minutes: 10)),
    );
    expect(expired, 1);
    final quota = await reviews.quota(deckId: deckId, now: now);
    expect(quota.reservedReview, 0);
    expect(quota.reservedNew, 0);

    final rows = await db.select(db.reviewSessions).get();
    expect(rows.single.status, 2);
    expect(session.total, 4);
  });

  test('会话结束后再评分被拒绝', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    await reviews.finishSession(sessionId: session.sessionId, now: now);
    await expectLater(
      reviews.submitReview(
        sessionId: session.sessionId,
        cardId: session.cardIds.first,
        grade: Grade.good,
        at: now,
        elapsedMs: 100,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('总闸耗尽后不再取卡', () async {
    final now = DateTime.now().toUtc();
    var sessions = 0;
    while (true) {
      final session = await reviews.startSession(deckId: deckId, now: now);
      if (session == null) break;
      sessions++;
      for (final cardId in session.cardIds) {
        await reviews.submitReview(
          sessionId: session.sessionId,
          cardId: cardId,
          grade: Grade.good,
          at: now,
          elapsedMs: 100,
        );
      }
      await reviews.finishSession(sessionId: session.sessionId, now: now);
      if (sessions > 10) fail('取卡次数异常');
    }
    final quota = await reviews.quota(deckId: deckId, now: now);
    // reviewPerDay=10，新卡子闸 5、卡片共 8 张 → 上限由总闸决定
    expect(quota.reviewCount, lessThanOrEqualTo(10));
    expect(quota.reservedReview, 0);
  });

  test('回收站：软删除后不出现在卡库，日志仍保留', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    final cardId = session.cardIds.first;
    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: now,
      elapsedMs: 100,
    );
    await cards.softDeleteCard(cardId);
    expect(await cards.findCard(cardId), isNull);
    final logs = await db.select(db.reviewLogs).get();
    expect(logs.length, 1);
  });
}
