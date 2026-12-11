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
    deckId = (await DriftDeckRepository(db).createDeck('标签科目')).id;
    await cards.createBasicCard(deckId: deckId, front: '语法题', back: 'a', tags: ['语法', '易错']);
    await cards.createBasicCard(deckId: deckId, front: '语法题2', back: 'b', tags: ['语法']);
    await cards.createBasicCard(deckId: deckId, front: '单词题', back: 'c', tags: ['单词']);
    await cards.createBasicCard(deckId: deckId, front: '无标签', back: 'd');
  });

  tearDown(() async => db.close());

  test('可用标签去重且排序', () async {
    expect(await cards.availableTags(deckId), ['单词', '易错', '语法']);
  });

  test('单标签过滤', () async {
    final result = await cards.listCards(deckId: deckId, tags: ['语法']);
    expect(result.map((c) => c.front).toSet(), {'语法题', '语法题2'});
  });

  test('多标签为「与」语义', () async {
    final result = await cards.listCards(deckId: deckId, tags: ['语法', '易错']);
    expect(result.single.front, '语法题');
  });

  test('不存在的标签返回空', () async {
    expect(await cards.listCards(deckId: deckId, tags: ['不存在']), isEmpty);
  });

  test('文本搜索与标签叠加', () async {
    final result = await cards.listCards(deckId: deckId, query: '2', tags: ['语法']);
    expect(result.single.front, '语法题2');
  });

  test('空标签列表等于不过滤', () async {
    final result = await cards.listCards(deckId: deckId);
    expect(result.length, 4);
  });
}
