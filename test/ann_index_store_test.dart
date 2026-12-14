import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ann_index.dart';
import 'package:paper_space/features/ai/ann_index_store.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';
import 'package:paper_space/features/ai/embedding_index.dart';

Float32List unitVec(int seed) {
  final rnd = math.Random(seed);
  final v = Float32List(BgeEmbedder.dimension);
  var norm = 0.0;
  for (var i = 0; i < v.length; i++) {
    final x = rnd.nextDouble() * 2 - 1;
    v[i] = x;
    norm += x * x;
  }
  final inv = 1 / math.sqrt(norm);
  for (var i = 0; i < v.length; i++) {
    v[i] *= inv;
  }
  return v;
}

void main() {
  late AppDatabase db;
  late AnnIndexStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = AnnIndexStore(db);
  });
  tearDown(() => db.close());

  Future<void> seedDeck(int deckId, String name) async {
    await db
        .into(db.decks)
        .insertOnConflictUpdate(
          DecksCompanion.insert(
            id: Value(deckId),
            name: name,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<int> seedCard(int deckId, int seed) async {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"f$seed","back":"b$seed"}',
            source: 'test',
            createdAt: ms,
            updatedAt: ms,
          ),
        );
    final v = unitVec(seed);
    final bytes = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      bytes.setFloat32(i * 4, v[i], Endian.little);
    }
    return db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 0,
            due: ms,
            embedding: Value(bytes.buffer.asUint8List()),
            embeddingModelVersion: const Value(
              EmbeddingIndexer.modelVersion,
            ),
          ),
        );
  }

  test('卡量没到阈值时不建索引', () async {
    await seedDeck(1, '小科目');
    for (var i = 0; i < 10; i++) {
      await seedCard(1, i);
    }
    final index = await store.ensure(deckId: 1, cardCount: 10);
    expect(index, isNull, reason: '10 张远低于 5000 阈值');
  });

  test('延迟超过阈值即使卡少也建索引', () async {
    await seedDeck(1, '慢科目');
    for (var i = 0; i < 12; i++) {
      await seedCard(1, i);
    }
    expect(store.shouldBuild(deckId: 1, cardCount: 12), isFalse);
    store.noteBruteLatency(1, AnnConfig.latencyThresholdMs + 1);
    expect(store.shouldBuild(deckId: 1, cardCount: 12), isTrue);
    final index = await store.ensure(deckId: 1, cardCount: 12);
    expect(index, isNotNull);
    expect(index!.length, 12);
  });

  test('卡数变化后 ensure 会重建', () async {
    await seedDeck(1, '增长科目');
    for (var i = 0; i < 12; i++) {
      await seedCard(1, i);
    }
    store.noteBruteLatency(1, 999);
    final first = await store.ensure(deckId: 1, cardCount: 12);
    expect(first!.length, 12);
    await seedCard(1, 99);
    final second = await store.ensure(deckId: 1, cardCount: 13);
    expect(second!.length, 13, reason: '卡数变了必须重建，否则新卡召不到');
  });

  test('没有向量的科目 rebuild 返回 null 并清掉旧索引', () async {
    await seedDeck(1, '空科目');
    final index = await store.rebuild(deckId: 1);
    expect(index, isNull);
    expect(store.cached(1), isNull);
  });

  test('clear 之后缓存为空', () async {
    await seedDeck(1, '科目');
    for (var i = 0; i < 10; i++) {
      await seedCard(1, i);
    }
    await store.rebuild(deckId: 1);
    expect(store.cached(1), isNotNull);
    store.clear();
    expect(store.cached(1), isNull);
  });
}
