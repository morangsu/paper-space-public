import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/deck_tree.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';
import 'package:paper_space/features/stats/stats_repository.dart';

void main() {
  late AppDatabase db;
  late DriftDeckRepository decks;
  late DriftCardRepository cards;

  setUp(() {
    db = AppDatabase.inMemory();
    decks = DriftDeckRepository(db);
    cards = DriftCardRepository(db);
  });

  tearDown(() => db.close());

  Future<Deck> makeRoot(String name) => decks.createDeck(name);

  Future<Deck> makeChild(Deck parent, String name) =>
      decks.createDeck(name, parentId: parent.id);

  group('科目树', () {
    test('子科目挂到父下，tree 给出两层结构', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      final vocab = await makeChild(jp, '词汇');
      final en = await makeRoot('英语 CET6');

      final tree = DeckTree.of(await decks.listDecks());
      expect(tree.rootIds, [jp.id, en.id]);
      expect(tree.childrenOf(jp.id).map((d) => d.id), [grammar.id, vocab.id]);
      expect(tree.childCount(jp.id), 2);
      expect(tree.isLeaf(grammar.id), isTrue);
      // 子树 id 是取卡范围的唯一口径，父必须含子。
      expect(tree.subtreeIds(jp.id), [jp.id, grammar.id, vocab.id]);
      expect(tree.subtreeIds(en.id), [en.id]);
    });

    test('拒绝把子科目再挂一层（限 2 层）', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      expect(
        () => decks.createDeck('动词', parentId: grammar.id),
        throwsA(isA<StateError>()),
      );
      expect((await decks.listDecks()).length, 2);
    });

    test('有子科目的科目不能被移动到别处（会变三层）', () async {
      final jp = await makeRoot('日语 N2');
      await makeChild(jp, '语法');
      final en = await makeRoot('英语 CET6');
      expect(
        () => decks.moveDeck(jp.id, en.id),
        throwsA(isA<StateError>()),
      );
      final tree = DeckTree.of(await decks.listDecks());
      expect(tree.isRoot(jp.id), isTrue);
    });

    test('子科目可以移回顶层', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      expect(await decks.moveDeck(grammar.id, null), isTrue);
      final tree = DeckTree.of(await decks.listDecks());
      expect(tree.rootIds, containsAll([jp.id, grammar.id]));
      expect(tree.childCount(jp.id), 0);
    });

    test('删除父科目会连带子科目一起进回收站', () async {
      final jp = await makeRoot('日语 N2');
      await makeChild(jp, '语法');
      await makeChild(jp, '词汇');
      final en = await makeRoot('英语 CET6');

      expect(await decks.archiveDeck(jp.id), 2);
      final tree = DeckTree.of(await decks.listDecks());
      expect(tree.rootIds, [en.id]);
      expect(tree.decks.length, 1);
    });

    test('路径标签：父「X（全部）」、子「X › Y」', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      final tree = DeckTree.of(await decks.listDecks());
      expect(deckScopeLabel(tree, jp.id), '日语 N2（全部）');
      expect(deckScopeLabel(tree, grammar.id), '日语 N2 › 语法');
      expect(deckScopeLabel(tree, null), '全部科目');
      expect(deckDisplayName(tree, grammar.id), '日语 N2 › 语法');
      expect(deckSubtitle(tree, jp), '含 1 个子科目');
      expect(deckSubtitle(tree, grammar), '属于 日语 N2');
    });

    test('父被删后孤儿子科目按根显示，不会消失', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      // 直接软删父，模拟脏数据/旧备份：子还挂着 parent_id。
      await db.customStatement(
        'UPDATE decks SET deleted_at = 1 WHERE id = ?',
        [jp.id],
      );
      final tree = DeckTree.of(await decks.listDecks());
      expect(tree.decks.map((d) => d.id), [grammar.id]);
      expect(tree.rootIds, [grammar.id]);
    });
  });

  group('取卡范围合并子科目', () {
    test('父科目取卡时子科目的卡一起进来', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      await cards.createBasicCard(deckId: jp.id, front: '父卡', back: 'A');
      await cards.createBasicCard(deckId: grammar.id, front: '子卡', back: 'B');

      final tree = DeckTree.of(await decks.listDecks());
      final onlyParent = await cards.listCards(deckId: jp.id);
      expect(onlyParent.length, 1);
      expect(onlyParent.first.front, '父卡');

      final merged = await cards.listCards(
        deckId: jp.id,
        deckIds: tree.subtreeIds(jp.id),
      );
      expect(merged.map((c) => c.front).toSet(), {'父卡', '子卡'});
    });

    test('统计口径同样合并，且不带子科目时不串科', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      final en = await makeRoot('英语 CET6');
      await cards.createBasicCard(deckId: jp.id, front: 'a', back: '1');
      await cards.createBasicCard(deckId: grammar.id, front: 'b', back: '2');
      await cards.createBasicCard(deckId: en.id, front: 'c', back: '3');

      final tree = DeckTree.of(await decks.listDecks());
      final scoped = await cards.stats(
        deckId: jp.id,
        deckIds: tree.subtreeIds(jp.id),
        now: DateTime.now().toUtc(),
      );
      expect(scoped.total, 2);
      final single = await cards.stats(
        deckId: grammar.id,
        now: DateTime.now().toUtc(),
      );
      expect(single.total, 1);
    });

    test('今日额度按节点汇总子科目，上限仍取父自己的配置', () async {
      final jp = await decks.createDeck(
        '日语 N2',
        config: DeckConfig.defaults.copyWith(reviewPerDay: 100),
      );
      final grammar = await makeChild(jp, '语法');
      final review = DriftReviewRepository(db);
      final now = DateTime.now().toUtc();
      final tree = DeckTree.of(await decks.listDecks());

      final quota = await review.quota(
        deckId: jp.id,
        now: now,
        scopeIds: tree.subtreeIds(jp.id),
      );
      expect(quota.reviewPerDay, 100);
      // 父子两科各自的计数器行都建了，合计从 0 起。
      expect(quota.reviewCount, 0);
      expect(grammar.parentId, jp.id);
    });
  });

  group('统计按父级聚合', () {
    test('各科待复习：父行含子级合计，子级单独列出', () async {
      final jp = await makeRoot('日语 N2');
      final grammar = await makeChild(jp, '语法');
      final en = await makeRoot('英语 CET6');
      await cards.createBasicCard(deckId: jp.id, front: 'a', back: '1');
      await cards.createBasicCard(deckId: grammar.id, front: 'b', back: '2');
      await cards.createBasicCard(deckId: en.id, front: 'c', back: '3');

      final stats = DriftStatsRepository(db);
      final rows = await stats.dueByDeck(now: DateTime.now().toUtc());
      final jpRow = rows.firstWhere((r) => r.deckId == jp.id);
      expect(jpRow.count, 2, reason: '父级合计 = 父 1 + 子 1');
      expect(jpRow.children.length, 1);
      expect(jpRow.children.first.deckId, grammar.id);
      expect(jpRow.children.first.count, 1);
    });
  });
}
