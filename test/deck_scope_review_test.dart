import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/deck_tree.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

void main() {
  late AppDatabase db;
  late DriftDeckRepository decks;
  late DriftCardRepository cards;
  late DriftReviewRepository review;

  setUp(() {
    db = AppDatabase.inMemory();
    decks = DriftDeckRepository(db);
    cards = DriftCardRepository(db);
    review = DriftReviewRepository(db);
  });

  tearDown(() => db.close());

  test('父科目的会话能取到子科目的卡，并且能评分', () async {
    final jp = await decks.createDeck('日语 N2');
    final grammar = await decks.createDeck('语法', parentId: jp.id);
    await cards.createBasicCard(deckId: grammar.id, front: 'へ', back: '方向');

    final tree = DeckTree.of(await decks.listDecks());
    final now = DateTime.now().toUtc();
    final session = await review.startSession(
      deckId: jp.id,
      now: now,
      scopeIds: tree.subtreeIds(jp.id),
    );
    expect(session, isNotNull);
    expect(session!.cardIds.length, 1, reason: '子科目的新卡要进来');

    // 关键：这张卡属于「语法」，而会话的 deck_id 是「日语 N2」。
    // 没有 scope 记录的话这里会抛「卡片不属于当前会话的科目」。
    final outcome = await review.submitReview(
      sessionId: session.sessionId,
      cardId: session.cardIds.first,
      grade: Grade.good,
      at: now.add(const Duration(seconds: 20)),
      elapsedMs: 20000,
    );
    expect(outcome.wasNew, isTrue);
    await review.finishSession(
      sessionId: session.sessionId,
      now: now.add(const Duration(seconds: 30)),
    );

    // 预留要还干净：否则父科目的「今日剩余」会凭空少了。
    final quota = await review.quota(
      deckId: jp.id,
      now: now,
      scopeIds: tree.subtreeIds(jp.id),
    );
    expect(quota.reservedReview, 0);
    expect(quota.reservedNew, 0);
    expect(quota.reviewCount, 1, reason: '评分照常计入今日复习');
    expect(grammar.parentId, jp.id);
  });

  test('单科会话不受 scope 影响（老行为不变）', () async {
    final jp = await decks.createDeck('日语 N2');
    await decks.createDeck('语法', parentId: jp.id);
    await cards.createBasicCard(deckId: jp.id, front: 'a', back: '1');

    final now = DateTime.now().toUtc();
    final session = await review.startSession(deckId: jp.id, now: now);
    expect(session!.cardIds.length, 1);
    final outcome = await review.submitReview(
      sessionId: session.sessionId,
      cardId: session.cardIds.first,
      grade: Grade.again,
      at: now.add(const Duration(seconds: 5)),
      elapsedMs: 5000,
    );
    expect(outcome.stateBefore, CardState.newCard);
  });
}
