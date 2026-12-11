import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late int deckA;
  late int deckB;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    final decks = DriftDeckRepository(db);
    deckA = (await decks.createDeck('科目 A')).id;
    deckB = (await decks.createDeck('科目 B')).id;
  });

  tearDown(() async => db.close());

  test('移动 basic note：notes 与 cards 的 deck_id 同事务更新，FSRS 不变', () async {
    final cardId = await cards.createBasicCard(deckId: deckA, front: '题', back: '答', tags: const ['x']);
    await db.customStatement(
      'UPDATE cards SET state = 2, stability = 9.5, reps = 5 WHERE id = ?',
      [cardId],
    );
    final noteId = (await cards.findCard(cardId))!.noteId;

    final moved = await cards.moveNote(noteId: noteId, newDeckId: deckB);
    expect(moved, 1);
    expect(await cards.listCards(deckId: deckA), isEmpty);
    final list = await cards.listCards(deckId: deckB);
    expect(list.single.id, cardId);
    expect(list.single.deckId, deckB);
    expect(list.single.stability, 9.5);
    expect(list.single.reps, 5);
    expect(list.single.tags, ['x']);

    final noteRow = await db.customSelect('SELECT deck_id FROM notes WHERE id = ?', variables: [
      Variable.withInt(noteId),
    ]).getSingle();
    expect(noteRow.read<int>('deck_id'), deckB);
  });

  test('移动 cloze note：其下多张派生卡一起移动', () async {
    await cards.createClozeNote(deckId: deckA, text: '{{c1::甲}}{{c2::乙}}');
    final before = await cards.listCards(deckId: deckA);
    final noteId = before.first.noteId;

    final moved = await cards.moveNote(noteId: noteId, newDeckId: deckB);
    expect(moved, 2);
    expect(await cards.listCards(deckId: deckA), isEmpty);
    final after = await cards.listCards(deckId: deckB);
    expect(after.map((c) => c.ord).toSet(), {1, 2});
    expect(after.every((c) => c.noteId == noteId), isTrue);
  });

  test('目标科目已有同内容时拒绝，且来源保持不变', () async {
    final cardId = await cards.createBasicCard(deckId: deckA, front: '重复题', back: '重复答');
    await cards.createBasicCard(deckId: deckB, front: '重复题', back: '重复答');
    final noteId = (await cards.findCard(cardId))!.noteId;

    await expectLater(
      cards.moveNote(noteId: noteId, newDeckId: deckB),
      throwsA(isA<MoveNoteError>()),
    );
    expect((await cards.listCards(deckId: deckA)).length, 1);
    expect((await cards.listCards(deckId: deckB)).length, 1);
  });

  test('目标科目不存在 / 已软删时拒绝', () async {
    final cardId = await cards.createBasicCard(deckId: deckA, front: '题', back: '答');
    final noteId = (await cards.findCard(cardId))!.noteId;
    await expectLater(
      cards.moveNote(noteId: noteId, newDeckId: 9999),
      throwsA(isA<MoveNoteError>()),
    );
  });

  test('来源科目有进行中的复习会话时拒绝', () async {
    final cardId = await cards.createBasicCard(deckId: deckA, front: '题', back: '答');
    final noteId = (await cards.findCard(cardId))!.noteId;
    final reviews = DriftReviewRepository(db);
    final session = await reviews.startSession(deckId: deckA, now: DateTime.now().toUtc());
    expect(session, isNotNull);

    await expectLater(
      cards.moveNote(noteId: noteId, newDeckId: deckB),
      throwsA(isA<MoveNoteError>()),
    );
    expect((await cards.listCards(deckId: deckA)).length, 1);
  });

  test('租约过期的会话不拦截移动（强杀 App 的僵尸会话）', () async {
    final cardId = await cards.createBasicCard(deckId: deckA, front: '题', back: '答');
    final noteId = (await cards.findCard(cardId))!.noteId;
    final reviews = DriftReviewRepository(db);
    final session = await reviews.startSession(deckId: deckA, now: DateTime.now().toUtc());
    expect(session, isNotNull);
    // 把租约改到过去，模拟会话已被放弃
    await db.customStatement(
      'UPDATE review_sessions SET expires_at = 1 WHERE id = ?',
      [session!.sessionId],
    );
    expect(await cards.moveNote(noteId: noteId, newDeckId: deckB), 1);
    expect((await cards.listCards(deckId: deckB)).length, 1);
  });

  test('移动到当前科目是空操作', () async {
    final cardId = await cards.createBasicCard(deckId: deckA, front: '题', back: '答');
    final noteId = (await cards.findCard(cardId))!.noteId;
    expect(await cards.moveNote(noteId: noteId, newDeckId: deckA), 0);
  });
}