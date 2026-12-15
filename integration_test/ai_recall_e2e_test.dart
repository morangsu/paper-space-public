// 端到端：真实库 + 真模型，走「提问 → 召回 → 组装上下文」全链路。
//
// 与 bge_index_test 的区别：那边直接测 VectorRecall；
// 这边测的是**会话里真正会走的那条路**——AiRecallService（含 pin、去重、
// 预算、向量→关键词降级），确保接进产品后的行为一致。
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ai_context.dart';
import 'package:paper_space/features/ai/ai_recall.dart';
import 'package:paper_space/features/ai/embedding_index.dart';
import 'package:paper_space/features/ai/vector_recall.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late DriftCardRepository cards;
  late AiRecallService recall;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    recall = AiRecallService(cards, vectors: VectorRecall(db));
    final ms = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.decks).insert(
      DecksCompanion.insert(id: const Value(1), name: '综合', createdAt: ms),
    );
  });

  tearDown(() => db.close());

  testWidgets('提问走完整召回链：向量命中 → 组装上下文', (tester) async {
    // 用真实仓库写入，走的是产品同一条写入路径（会触发向量标记）。
    await cards.createBasicCard(
      deckId: 1,
      front: '线粒体',
      back: '细胞的能量工厂',
      tags: const ['生物'],
    );
    await cards.createBasicCard(
      deckId: 1,
      front: '欧姆定律',
      back: '电压等于电流乘以电阻',
      tags: const ['物理'],
    );
    await cards.createBasicCard(
      deckId: 1,
      front: '间隔重复',
      back: '拉长复习间隔提高长期记忆',
      tags: const ['方法'],
    );

    final indexer = EmbeddingIndexer(db);
    expect(await indexer.pendingCount(), 3);
    await indexer.syncPending();
    expect(await indexer.pendingCount(), 0);

    // 1) 语义召回：问法里不含卡片任何原词。
    final hits = await recall.recall(
      deckId: 1,
      query: '细胞靠什么供能',
      limit: 3,
    );
    // ignore: avoid_print
    print('[E2E] hits=${hits.map((h) => h.line).toList()}');
    expect(hits, isNotEmpty);
    expect(hits.first.line, contains('线粒体'));
    // 阈值 0.45 + 相对门槛之后，不该再混进「欧姆定律」这种无关卡。
    expect(hits.map((h) => h.line).join(' ').contains('欧姆定律'), isFalse);

    // 2) 组装进上下文：卡片要真的出现在召那段里。
    final plan = planAiContext(
      sessionPrompt: '你是学习助手',
      memories: const [],
      recalledCards: [for (final h in hits) h.line],
      messages: const [],
    );
    // ignore: avoid_print
    print('[E2E] recall_section=${plan.recalledCards.length}');
    expect(plan.recalledCards, isNotEmpty);
    expect(plan.recalledCards.join(' '), contains('线粒体'));

    // 3) 改卡正文后，旧向量不该再命中。
    final first = await cards.findCard(1);
    await cards.updateBasicCard(
      cardId: first!.id,
      front: '光合作用',
      back: '把光能转化为化学能',
    );
    expect(await indexer.pendingCount(), greaterThan(0));
    await indexer.syncPending();

    final after = await recall.recall(deckId: 1, query: '细胞靠什么供能', limit: 3);
    final joined = after.map((h) => h.line).join(' ');
    // ignore: avoid_print
    print('[E2E] after_edit=${after.length}');
    // 线粒体已被改成光合作用，不该再因旧向量被召回。
    expect(joined.contains('线粒体'), isFalse);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('向量不可用时不报错，降级到关键词', (tester) async {
    await cards.createBasicCard(deckId: 1, front: '线粒体', back: '能量工厂');

    // 不建索引，直接问：应该走关键词兜底而不是抛异常。
    final hits = await recall.recall(deckId: 1, query: '线粒体', limit: 3);
    // ignore: avoid_print
    print('[E2E] fallback_hits=${hits.length}');
    expect(hits, isNotEmpty);
    expect(hits.first.line, contains('线粒体'));
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('pin 的卡排在语义命中之前且不重复', (tester) async {
    final a = await cards.createBasicCard(deckId: 1, front: '线粒体', back: '能量工厂');
    await cards.createBasicCard(deckId: 1, front: '欧姆定律', back: 'U=IR');
    await EmbeddingIndexer(db).syncPending();

    final hits = await recall.recall(
      deckId: 1,
      query: '细胞靠什么供能',
      pinnedCardIds: [a],
      limit: 3,
    );
    // ignore: avoid_print
    print('[E2E] pinned_first=${hits.first.cardId}');
    expect(hits.first.cardId, a);
    // 同一个 id 不该出现两次。
    expect(hits.map((h) => h.cardId).toSet().length, hits.length);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
