import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ann_index_store.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';
import 'package:paper_space/features/ai/embedding_index.dart';

Float32List unitVec(int seed) {
  final v = Float32List(BgeEmbedder.dimension);
  // 单位向量：seed 决定非零坐标，便于区分卡。
  v[seed % BgeEmbedder.dimension] = 1.0;
  return v;
}

Uint8List vecBytes(Float32List v) {
  final b = ByteData(v.length * 4);
  for (var i = 0; i < v.length; i++) {
    b.setFloat32(i * 4, v[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  late AppDatabase db;
  late AnnIndexStore store;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    store = AnnIndexStore(db);
    deckId = await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '科', createdAt: 1));
  });
  tearDown(() => db.close());

  Future<int> seedCard(int seed) async {
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"q$seed","back":"a$seed"}',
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
            embedding: Value(vecBytes(unitVec(seed))),
            embeddingModelVersion: const Value(EmbeddingIndexer.modelVersion),
          ),
        );
  }

  test('张数不变但向量代次变了：ensure 会重建索引', () async {
    for (var i = 0; i < 12; i++) {
      await seedCard(i);
    }
    store.noteBruteLatency(deckId, 999);
    final first = await store.ensure(deckId: deckId, cardCount: 12);
    expect(first, isNotNull);
    final firstBuilt = first!.buildMs;
    // 模拟「改卡后重新补齐」：卡数仍是 12，但本科向量代次 +1。
    EmbeddingIndexer.markDeckWritten([deckId]);
    final second = await store.ensure(deckId: deckId, cardCount: 12);
    expect(second, isNotNull);
    expect(identical(first, second), isFalse, reason: '向量代次变化必须重建，不能复用旧索引');
    expect(second!.length, 12);
    // 代次不变时复用同一对象。
    final third = await store.ensure(deckId: deckId, cardCount: 12);
    expect(identical(second, third), isTrue);
    // 只为让 firstBuilt 被读一次，避免未使用告警（buildMs 数值本身不作为断言）。
    expect(firstBuilt, greaterThanOrEqualTo(0));
  });

  test('并发 ensure 共享同一轮训练，不重复建', () async {
    for (var i = 0; i < 12; i++) {
      await seedCard(i);
    }
    store.noteBruteLatency(deckId, 999);
    final results = await Future.wait([
      store.ensure(deckId: deckId, cardCount: 12),
      store.ensure(deckId: deckId, cardCount: 12),
    ]);
    expect(identical(results[0], results[1]), isTrue);
  });

  test('warm 预建：到阈值/延迟阈值后后台先建好，ensure 直接用现成索引', () async {
    for (var i = 0; i < 12; i++) {
      await seedCard(i);
    }
    // 12 张未到 5000 阈值、也没记延迟：warm 不建。
    expect(await store.warm(deckId: deckId, cardCount: 12), isNull);
    expect(store.cached(deckId), isNull);
    store.noteBruteLatency(deckId, 999);
    final warmed = await store.warm(deckId: deckId, cardCount: 12);
    expect(warmed, isNotNull);
    final ensured = await store.ensure(deckId: deckId, cardCount: 12);
    expect(identical(warmed, ensured), isTrue, reason: '预热后 ensure 不该重新建');
  });

  test('clear 会丢掉缓存与在建任务', () async {
    for (var i = 0; i < 12; i++) {
      await seedCard(i);
    }
    store.noteBruteLatency(deckId, 999);
    await store.warm(deckId: deckId, cardCount: 12);
    expect(store.cached(deckId), isNotNull);
    store.clear();
    expect(store.cached(deckId), isNull);
  });

  test('后台预建进行中：ensure 不等待，直接返回 null 让召回暴力扫', () async {
    for (var i = 0; i < 12; i++) {
      await seedCard(i);
    }
    store.noteBruteLatency(deckId, 999);
    final warming = store.warm(deckId: deckId, cardCount: 12);
    // 不 await 预建，立刻 ensure：不能挂在几十秒的 k-means 上。
    final ensured = await store.ensure(deckId: deckId, cardCount: 12);
    expect(ensured, isNull, reason: '预建期间 ensure 应让路给暴力扫');
    await warming;
    final after = await store.ensure(deckId: deckId, cardCount: 12);
    expect(after, isNotNull, reason: '预建完成后召回直接用上索引');
  });
}
