import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    deckId = (await DriftDeckRepository(db).createDeck('填空科目')).id;
  });

  tearDown(() async => db.close());

  test('一个 note 按唯一 cN 派生多张卡，ord 用 cN 编号', () async {
    final firstCardId = await cards.createClozeNote(
      deckId: deckId,
      text: '{{c1::甲}} 与 {{c2::乙}}',
      tags: const ['语法'],
    );

    final list = await cards.listCards(deckId: deckId);
    expect(list.length, 2);
    expect(list.map((c) => c.ord).toSet(), {1, 2});
    expect(list.every((c) => c.noteId == list.first.noteId), isTrue);
    expect(list.map((c) => c.id), contains(firstCardId));

    final first = list.firstWhere((c) => c.ord == 1);
    expect(first.clozeText, '{{c1::甲}} 与 {{c2::乙}}');
    expect(first.front, '[...] 与 乙');
    expect(first.back, '甲 与 乙');
    expect(first.tags, ['语法']);
    expect(first.modelType.wire, 'cloze');
  });

  test('重派生：ord 对得上的卡保留 FSRS 状态，删掉空软删卡片', () async {
    final cardId = await cards.createClozeNote(deckId: deckId, text: '{{c1::甲}}{{c2::乙}}');
    final before = await cards.listCards(deckId: deckId);
    final ord1 = before.firstWhere((c) => c.ord == 1);
    final ord2 = before.firstWhere((c) => c.ord == 2);

    await db.customStatement(
      'UPDATE cards SET state = 2, stability = 5.0, reps = 3 WHERE id = ?',
      [ord1.id],
    );

    await cards.updateClozeNote(cardId: cardId, text: '{{c1::甲}}{{c3::丙}}');

    final after = await cards.listCards(deckId: deckId);
    expect(after.map((c) => c.ord).toSet(), {1, 3});
    final kept = after.firstWhere((c) => c.ord == 1);
    expect(kept.id, ord1.id);
    expect(kept.state.value, 2);
    expect(kept.stability, 5.0);
    expect(kept.reps, 3);
    expect(await cards.findCard(ord2.id), isNull);
  });

  test('删掉的空再次加回来时复活原行（不新增墓碑）', () async {
    final cardId = await cards.createClozeNote(deckId: deckId, text: '{{c1::甲}}{{c2::乙}}');
    final before = await cards.listCards(deckId: deckId);
    final ord2 = before.firstWhere((c) => c.ord == 2);

    await cards.updateClozeNote(cardId: cardId, text: '{{c1::甲}}');
    expect(await cards.findCard(ord2.id), isNull);
    final tombstones = await db.customSelect(
      'SELECT id FROM cards WHERE note_id = ? AND ord = 2 AND deleted_at IS NOT NULL',
      variables: [Variable.withInt(ord2.noteId)],
    ).get();
    expect(tombstones.length, 1);

    await cards.updateClozeNote(cardId: cardId, text: '{{c1::甲}}{{c2::乙}}');
    final revived = await db.customSelect(
      'SELECT id, deleted_at FROM cards WHERE note_id = ? AND ord = 2',
      variables: [Variable.withInt(ord2.noteId)],
    ).get();
    expect(revived.length, 1, reason: '应复活原行而不是再插一行');
    expect(revived.first.read<int>('id'), ord2.id);
    expect(revived.first.read<int?>('deleted_at'), isNull);
    expect(await cards.findCard(ord2.id), isNotNull);
  });

  test('删除一张填空卡 = 整条笔记（所有兄弟卡）进入回收站', () async {
    final cardId = await cards.createClozeNote(deckId: deckId, text: '{{c1::甲}}{{c2::乙}}');
    await cards.softDeleteCard(cardId);
    expect(await cards.listCards(deckId: deckId), isEmpty);
  });

  test('注释去重键按展开后的答案文本计算', () async {
    await cards.createClozeNote(deckId: deckId, text: '关键词是{{c1::甲}}');
    final keys = await cards.existingDedupeKeys(deckId);
    expect(keys.length, 1);
  });
}