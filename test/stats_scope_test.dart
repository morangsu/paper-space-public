import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/deck_tree.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';
import 'package:paper_space/features/stats/stats_repository.dart';

void main() {
  late AppDatabase db;
  late DriftDeckRepository decks;
  late DriftCardRepository cards;
  late DriftReviewRepository review;
  late DriftStatsRepository stats;

  setUp(() {
    db = AppDatabase.inMemory();
    decks = DriftDeckRepository(db);
    cards = DriftCardRepository(db);
    review = DriftReviewRepository(db);
    stats = DriftStatsRepository(db);
  });

  tearDown(() => db.close());

  test('带 scope 的统计读取不会因为占位符数量不符而炸', () async {
    // 这条覆盖真机上「总览一直转圈」的根因：review_logs 的 JOIN 过滤
    // 写成单数占位符却传了集合变量，Drift 直接抛参数个数不符。
    final jp = await decks.createDeck('日语 N2');
    final grammar = await decks.createDeck('语法', parentId: jp.id);
    await cards.createBasicCard(deckId: jp.id, front: 'a', back: '1');
    await cards.createBasicCard(deckId: grammar.id, front: 'b', back: '2');

    final now = DateTime.now().toUtc();
    final session = await review.startSession(
      deckId: jp.id,
      now: now,
      scopeIds: [jp.id, grammar.id],
    );
    await review.submitReview(
      sessionId: session!.sessionId,
      cardId: session.cardIds.first,
      grade: Grade.good,
      at: now.add(const Duration(seconds: 20)),
      elapsedMs: 20000,
    );

    final tree = DeckTree.of(await decks.listDecks());
    final snapshot = await stats.load(
      deckId: jp.id,
      now: now,
      scopeIds: tree.subtreeIds(jp.id),
    );
    expect(snapshot.total, 2);
    expect(snapshot.todayReview, 1);
    expect(snapshot.reviewTotal30, 1);
    expect(snapshot.streak, greaterThanOrEqualTo(1));
  });

  test('全部科目的统计仍然可用（不加过滤）', () async {
    final jp = await decks.createDeck('日语 N2');
    await cards.createBasicCard(deckId: jp.id, front: 'a', back: '1');
    final snapshot = await stats.load(now: DateTime.now().toUtc());
    expect(snapshot.total, 1);
    expect(snapshot.label, '全部科目');
  });
}
