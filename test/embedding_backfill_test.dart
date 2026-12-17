import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/embedding_index.dart';

/// 向量补齐的单元测试（不碰 ONNX：注入 fake embed 函数）。
///
/// 覆盖 3 个真实缺陷修复：
/// 1) 一次补齐最多 2000 张，5000 张要分 3 次启动才补完 → syncAllPending 一轮补完
/// 2) 改卡后张数不变，ANN 索引不失效 → 按科向量写入代次 revisionFor
/// 3) 空文本卡只写 model_version 不写回 embedding NULL → 改空后旧向量残留
void main() {
  late AppDatabase db;
  late int embedCalls;

  Float32List fakeEmbed(String text) {
    embedCalls++;
    final v = Float32List(512);
    v[0] = 1;
    return v;
  }

  Future<int> seedDeck(String name) =>
      db.into(db.decks).insert(DecksCompanion.insert(name: name, createdAt: 1));

  Future<int> seedCard({
    required int deckId,
    String front = '问题',
    String back = '答案',
  }) async {
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"$front","back":"$back"}',
            source: 'test',
            createdAt: 1,
            updatedAt: 1,
          ),
        );
    return db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 0,
            due: 1,
          ),
        );
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    embedCalls = 0;
  });
  tearDown(() => db.close());

  EmbeddingIndexer indexer() =>
      EmbeddingIndexer(db, embed: (t) async => fakeEmbed(t));

  test('syncAllPending 一轮补完超过单轮上限的卡（2500 张，单轮 1000）', () async {
    final deckId = await seedDeck('大科');
    for (var i = 0; i < 2500; i++) {
      await seedCard(deckId: deckId, front: '问题 $i');
    }
    final ix = indexer();
    expect(await ix.pendingCount(), 2500);
    final total = await ix.syncAllPending(maxCards: 1000);
    expect(total, 2500, reason: '一次调用应把全部待补齐的卡补完');
    expect(await ix.pendingCount(), 0);
    expect(embedCalls, 2500, reason: '每张卡只该推理一次');
  });

  test('待补齐 0 张时不加载模型也不推理', () async {
    final deckId = await seedDeck('空科');
    await seedCard(deckId: deckId);
    final ix = indexer();
    await ix.syncAllPending();
    embedCalls = 0;
    expect(await ix.syncAllPending(), 0);
    expect(embedCalls, 0);
  });

  test('并发 requestBackfill 合并成一轮，不重复推理', () async {
    final deckId = await seedDeck('并发');
    for (var i = 0; i < 5; i++) {
      await seedCard(deckId: deckId, front: '问 $i');
    }
    final ix = indexer();
    await Future.wait([ix.requestBackfill(), ix.requestBackfill()]);
    expect(embedCalls, 5);
    expect(await ix.pendingCount(), 0);
  });

  test('按科记向量写入代次：本科写入才 +1，别科不影响', () async {
    final a = await seedDeck('科A');
    final b = await seedDeck('科B');
    final beforeA = EmbeddingIndexer.revisionFor(a);
    final beforeB = EmbeddingIndexer.revisionFor(b);
    await seedCard(deckId: a, front: 'A卡');
    await indexer().syncAllPending();
    expect(EmbeddingIndexer.revisionFor(a), greaterThan(beforeA));
    expect(
      EmbeddingIndexer.revisionFor(b),
      beforeB,
      reason: '补 A 科不该让 B 科索引失效',
    );
  });

  test('正文改空后清掉旧向量字节，不把旧向量当有效结果', () async {
    final deckId = await seedDeck('改空');
    final cardId = await seedCard(deckId: deckId, front: '线粒体');
    final ix = indexer();
    await ix.syncAllPending();
    var row = await db
        .customSelect(
          'SELECT embedding FROM cards WHERE id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    expect(row.read<Uint8List?>('embedding'), isNotNull);
    // 把正文改成空 JSON，并标脏。
    await db.customStatement(
      'UPDATE notes SET fields_json = ? WHERE deck_id = ?',
      ['{}', deckId],
    );
    await ix.markDirty([cardId]);
    await ix.syncAllPending();
    row = await db
        .customSelect(
          'SELECT embedding, embedding_model_version FROM cards WHERE id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    expect(row.read<Uint8List?>('embedding'), isNull, reason: '旧向量必须清掉');
    expect(
      row.read<String?>('embedding_model_version'),
      EmbeddingIndexer.modelVersion,
    );
    expect(await ix.pendingCount(), 0, reason: '空文本也要落版本标记，不能每轮重选');
  });
}
