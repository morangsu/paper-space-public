import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';
import 'package:paper_space/features/trash/trash_repository.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late DriftReviewRepository reviews;
  late DriftTrashRepository trash;
  late int deckId;
  late int cardId;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    reviews = DriftReviewRepository(db);
    trash = DriftTrashRepository(db);
    deckId = (await DriftDeckRepository(db).createDeck('回收站科目')).id;
    cardId = await cards.createBasicCard(deckId: deckId, front: '会被删的题', back: '答案');
  });

  tearDown(() async => db.close());

  test('软删除后进入回收站，恢复后回到卡库', () async {
    await cards.softDeleteCard(cardId);
    expect(await cards.findCard(cardId), isNull);

    final items = await trash.listItems();
    expect(items.length, 1);
    expect(items.single.kind, TrashKind.note);
    expect(items.single.cardCount, 1);

    await trash.restoreNote(items.single.id);
    expect((await cards.findCard(cardId))?.front, '会被删的题');
    expect(await trash.listItems(), isEmpty);
  });

  test('恢复已删科目（含其下笔记与卡片）', () async {
    await DriftDeckRepository(db).archiveDeck(deckId);
    await db.customStatement('UPDATE notes SET deleted_at = 1 WHERE deck_id = ?', [deckId]);
    await db.customStatement('UPDATE cards SET deleted_at = 1 WHERE deck_id = ?', [deckId]);

    final items = await trash.listItems();
    expect(items.single.kind, TrashKind.deck);

    await trash.restoreDeck(deckId);
    expect(await cards.findCard(cardId), isNotNull);
    expect(await trash.listItems(), isEmpty);
  });

  test('彻底删除默认保留日志：card_id 置 NULL', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: now,
      elapsedMs: 100,
    );
    await reviews.finishSession(sessionId: session.sessionId, now: now);
    final noteId = (await cards.findCard(cardId))!.noteId;

    await cards.softDeleteCard(cardId);
    await trash.purgeNote(noteId, deleteLogs: false);

    final cardRows = await db.customSelect('SELECT id FROM cards WHERE id = ?', variables: [Variable.withInt(cardId)]).get();
    expect(cardRows, isEmpty);
    final noteRows = await db.customSelect('SELECT id FROM notes WHERE id = ?', variables: [Variable.withInt(noteId)]).get();
    expect(noteRows, isEmpty);
    final logs = await db.select(db.reviewLogs).get();
    expect(logs.length, 1);
    expect(logs.single.cardId, isNull);
  });

  test('彻底删除并勾选清日志：日志被删除', () async {
    final now = DateTime.now().toUtc();
    final session = (await reviews.startSession(deckId: deckId, now: now))!;
    await reviews.submitReview(
      sessionId: session.sessionId,
      cardId: cardId,
      grade: Grade.again,
      at: now,
      elapsedMs: 100,
    );
    final noteId = (await cards.findCard(cardId))!.noteId;
    await cards.softDeleteCard(cardId);
    await trash.purgeNote(noteId, deleteLogs: true);
    expect(await db.select(db.reviewLogs).get(), isEmpty);
  });

  test('彻底删除科目：卡片/笔记/计数器/会话一并清除', () async {
    final now = DateTime.now().toUtc();
    await reviews.quota(deckId: deckId, now: now);
    await DriftDeckRepository(db).archiveDeck(deckId);
    await trash.purgeDeck(deckId, deleteLogs: false);

    expect(await db.customSelect('SELECT COUNT(*) AS c FROM decks').getSingle().then((r) => r.read<int>('c')), 0);
    expect(await db.customSelect('SELECT COUNT(*) AS c FROM cards').getSingle().then((r) => r.read<int>('c')), 0);
    expect(await db.customSelect('SELECT COUNT(*) AS c FROM daily_counters').getSingle().then((r) => r.read<int>('c')), 0);
  });

  test('部分唯一索引冲突时恢复失败且不半途生效', () async {
    final noteId = (await cards.findCard(cardId))!.noteId;
    await cards.softDeleteCard(cardId);
    // 手工插入同 (note_id, ord) 的活跃卡，制造冲突
    await db.customStatement(
      'INSERT INTO cards (note_id, deck_id, ord, state, due) VALUES (?, ?, 0, 0, 0)',
      [noteId, deckId],
    );

    await expectLater(trash.restoreNote(noteId), throwsA(isA<StateError>()));
    final noteRow = await db.customSelect('SELECT deleted_at FROM notes WHERE id = ?', variables: [Variable.withInt(noteId)]).getSingle();
    expect(noteRow.read<int?>('deleted_at'), isNotNull);
  });
}
