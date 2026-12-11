import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/cards/dedupe.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    deckId = (await DriftDeckRepository(db).createDeck('选择科目')).id;
  });

  tearDown(() async => db.close());

  test('一条 note 派生一张卡，映射题干/选项/答案', () async {
    final cardId = await cards.createChoiceNote(
      deckId: deckId,
      question: '水的化学式？',
      options: const ['H2O', 'CO2', 'O2'],
      answer: 0,
      tags: const ['化学'],
    );

    final list = await cards.listCards(deckId: deckId);
    expect(list.length, 1);
    final card = list.single;
    expect(card.id, cardId);
    expect(card.ord, 0);
    expect(card.modelType.wire, 'choice');
    expect(card.choiceQuestion, '水的化学式？');
    expect(card.choiceOptions, ['H2O', 'CO2', 'O2']);
    expect(card.choiceAnswer, 0);
    expect(card.front, '水的化学式？');
    expect(card.back, contains('3 个选项'));
    expect(card.tags, ['化学']);
  });

  test('更新保留同一张卡与 FSRS 状态（不重派生）', () async {
    final cardId = await cards.createChoiceNote(
      deckId: deckId,
      question: '1+1=?',
      options: const ['1', '2'],
      answer: 1,
    );
    await db.customStatement(
      'UPDATE cards SET state = 2, stability = 7.5, reps = 4 WHERE id = ?',
      [cardId],
    );

    await cards.updateChoiceNote(
      cardId: cardId,
      question: '1+1 等于？',
      options: const ['1', '2', '3'],
      answer: 1,
      tags: const ['数学'],
    );

    final list = await cards.listCards(deckId: deckId);
    expect(list.length, 1, reason: '仍是一条 note 一张卡');
    final card = list.single;
    expect(card.id, cardId);
    expect(card.choiceQuestion, '1+1 等于？');
    expect(card.choiceOptions.length, 3);
    expect(card.choiceAnswer, 1);
    expect(card.tags, ['数学']);
    expect(card.state.value, 2);
    expect(card.stability, 7.5);
    expect(card.reps, 4);
  });

  test('去重键按题干 + 选项序列计算，可用 existingDedupeKeys 命中', () async {
    await cards.createChoiceNote(
      deckId: deckId,
      question: '首都是？',
      options: const ['北京', '上海'],
      answer: 0,
    );
    final keys = await cards.existingDedupeKeys(deckId);
    final expected = choiceDedupeKey(question: '首都是？', options: const ['北京', '上海']);
    expect(keys, contains(expected));
    expect(
      expected,
      isNot(choiceDedupeKey(question: '首都是？', options: const ['上海', '北京'])),
      reason: '选项顺序影响正确项，不能视为同一条',
    );
  });
}