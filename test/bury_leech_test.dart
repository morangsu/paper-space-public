import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late DriftReviewRepository reviews;
  late DriftDeckRepository decks;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    reviews = DriftReviewRepository(db);
    decks = DriftDeckRepository(db);
    deckId = (await decks.createDeck('bury 科目')).id;
  });

  tearDown(() async => db.close());

  Future<int?> buriedOf(int cardId) async {
    final rows = await db.customSelect(
      'SELECT buried_until FROM cards WHERE id = ?',
      variables: [Variable.withInt(cardId)],
    ).get();
    return rows.first.read<int?>('buried_until');
  }

  test('评分后同笔记兄弟卡自动埋到明天（不再进当日队列）', () async {
    await decks.updateConfig(deckId, const DeckConfig(autoBurySiblings: true));
    await cards.createClozeNote(deckId: deckId, text: '{{c1::甲}}{{c2::乙}}');
    final list = await cards.listCards(deckId: deckId);
    final first = list.firstWhere((c) => c.ord == 1);
    final sibling = list.firstWhere((c) => c.ord == 2);
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    expect(session.cardIds, containsAll(<int>[first.id, sibling.id]));

    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: first.id,
      grade: Grade.good,
      at: now,
      elapsedMs: 800,
    );

    final buried = await buriedOf(sibling.id);
    expect(buried, isNotNull);
    expect(buried! > now.millisecondsSinceEpoch, isTrue);
    expect((await cards.findCard(sibling.id))!.isBuried, isTrue);
  });

  test('手动 bury 后取卡排除，unbury 后恢复；不写复习日志', () async {
    final cardId = await cards.createBasicCard(deckId: deckId, front: '题', back: '答');
    final noteId = (await cards.findCard(cardId))!.noteId;
    final now = DateTime.now().toUtc();

    expect(await cards.buryNote(noteId: noteId), 1);
    expect(await reviews.startSession(deckId: deckId, now: now), isNull);

    expect(await cards.unburyNote(noteId: noteId), 1);
    final session = await reviews.startSession(deckId: deckId, now: now);
    expect(session, isNotNull);
    expect(session!.cardIds, contains(cardId));

    final logs = await db.customSelect('SELECT COUNT(*) AS c FROM review_logs').get();
    expect(logs.first.read<int>('c'), 0, reason: 'bury 不应写评分日志');
  });

  test('lapses 达阈值：标记 leech 并按动作挂起', () async {
    await decks.updateConfig(deckId, const DeckConfig(leechThreshold: 1));
    final cardId = await cards.createBasicCard(deckId: deckId, front: '题', back: '答');
    await db.customStatement(
      'UPDATE cards SET state = 2, due = 1, stability = 5.0, difficulty = 5.0 WHERE id = ?',
      [cardId],
    );
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;

    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: cardId,
      grade: Grade.again,
      at: now,
      elapsedMs: 900,
    );

    final card = (await cards.findCard(cardId))!;
    expect(card.lapses, 1);
    expect(card.leech, isTrue);
    expect(card.suspended, isTrue);

    await cards.clearLeech(cardId);
    final cleared = (await cards.findCard(cardId))!;
    expect(cleared.leech, isFalse);
    expect(cleared.suspended, isFalse);
  });

  test('leech 动作 = 只标记时不挂起', () async {
    await decks.updateConfig(
      deckId,
      const DeckConfig(leechThreshold: 1, leechAction: LeechAction.markOnly),
    );
    final cardId = await cards.createBasicCard(deckId: deckId, front: '题', back: '答');
    await db.customStatement(
      'UPDATE cards SET state = 2, due = 1, stability = 5.0, difficulty = 5.0 WHERE id = ?',
      [cardId],
    );
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: cardId,
      grade: Grade.again,
      at: now,
      elapsedMs: 900,
    );
    final card = (await cards.findCard(cardId))!;
    expect(card.leech, isTrue);
    expect(card.suspended, isFalse);
  });
}