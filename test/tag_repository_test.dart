import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/tags/tag_repository.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late DriftTagRepository tags;
  late int deckId;
  late int noteId1;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    tags = DriftTagRepository(db);
    deckId = (await DriftDeckRepository(db).createDeck('标签科目')).id;
    final card1 = await cards.createBasicCard(deckId: deckId, front: 'a', back: '1', tags: const ['语法', '易错']);
    await cards.createBasicCard(deckId: deckId, front: 'b', back: '2', tags: const ['语法']);
    await cards.createClozeNote(deckId: deckId, text: '{{c1::甲}}{{c2::乙}}', tags: const ['语法']);
    noteId1 = (await cards.findCard(card1))!.noteId;
  });

  tearDown(() async => db.close());

  Future<List<String>> tagsOf(int noteId) async {
    final rows = await db.customSelect(
      'SELECT tags_json FROM notes WHERE id = ?',
      variables: [Variable.withInt(noteId)],
    ).get();
    final raw = rows.first.read<String>('tags_json');
    return (jsonDecode(raw) as List).cast<String>();
  }

  test('按使用量排序并给出笔记数 / 卡片数', () async {
    final usage = await tags.list(deckId);
    expect(usage.map((u) => u.tag), ['语法', '易错']);
    final grammar = usage.firstWhere((u) => u.tag == '语法');
    expect(grammar.noteCount, 3);
    expect(grammar.cardCount, 4, reason: '一条两空填空派生 2 张卡');
    final typo = usage.firstWhere((u) => u.tag == '易错');
    expect(typo.noteCount, 1);
  });

  test('重命名成已有标签即合并去重', () async {
    final affected = await tags.rename(deckId: deckId, from: '易错', to: '语法');
    expect(affected, 1);
    final usage = await tags.list(deckId);
    expect(usage.map((u) => u.tag), ['语法']);
    expect(usage.single.noteCount, 3);
    expect(await tagsOf(noteId1), ['语法'], reason: '合并后不应残留重复项');
  });

  test('删除标签只移除标签，不删卡', () async {
    final affected = await tags.remove(deckId: deckId, tag: '易错');
    expect(affected, 1);
    expect(await tagsOf(noteId1), ['语法']);
    expect((await cards.listCards(deckId: deckId)).length, 4);
  });

  test('作用域仅当前科目：别的科目的同名标签不受影响', () async {
    final otherDeck = (await DriftDeckRepository(db).createDeck('另一个科目')).id;
    await cards.createBasicCard(deckId: otherDeck, front: 'c', back: '3', tags: const ['语法']);
    await tags.rename(deckId: deckId, from: '语法', to: '文法');
    final otherUsage = await tags.list(otherDeck);
    expect(otherUsage.single.tag, '语法');
    final usage = await tags.list(deckId);
    expect(usage.map((u) => u.tag), contains('文法'));
  });

  test('标签改名/删除/加标签会让对应卡片向量过期', () async {
    // 向量文本含标签：标签变了旧向量就过期，否则改标签后语义召回还是旧标签。
    Future<String?> versionOf(int noteId) async {
      final rows = await db.customSelect(
        'SELECT embedding_model_version FROM cards WHERE note_id = ?',
        variables: [Variable.withInt(noteId)],
      ).get();
      return rows.first.read<String?>('embedding_model_version');
    }
    for (final card in await cards.listCards(deckId: deckId)) {
      await db.customStatement(
        'UPDATE cards SET embedding_model_version = ? WHERE id = ?',
        ['bge-small-zh-int8@1', card.id],
      );
    }
    await tags.rename(deckId: deckId, from: '易错', to: '易混淆');
    expect(await versionOf(noteId1), isNull, reason: '改标签后旧向量必须作废');

    // 再补回版本标记后删标签，同样要作废。
    await db.customStatement(
      'UPDATE cards SET embedding_model_version = ? WHERE note_id = ?',
      ['bge-small-zh-int8@1', noteId1],
    );
    await tags.remove(deckId: deckId, tag: '语法');
    expect(await versionOf(noteId1), isNull, reason: '删标签后旧向量必须作废');

    await db.customStatement(
      'UPDATE cards SET embedding_model_version = ? WHERE note_id = ?',
      ['bge-small-zh-int8@1', noteId1],
    );
    await tags.addTagToNote(noteId: noteId1, tag: '新增');
    expect(await versionOf(noteId1), isNull, reason: '加标签后旧向量必须作废');
  });
}
