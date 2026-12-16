import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull, isNotNull;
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

Uint8List vecBytes(Float32List v) {
  final bytes = ByteData(v.length * 4);
  for (var i = 0; i < v.length; i++) {
    bytes.setFloat32(i * 4, v[i], Endian.little);
  }
  return bytes.buffer.asUint8List();
}

/// P1-7：5000 卡阈值在真实 AnnIndexStore 路径上的规模验证（host，内存库）。
/// 5100 张卡（> AnnConfig.cardThreshold=5000）→ ensure() 自动建 IVF 索引；
/// 覆盖「卡量达到阈值就触发索引」这一分支，不读设备用户库。
void main() {
  test('5100 张卡触发 IVF 索引且召回可用', () async {
    const n = 5100;
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final deckId = await db.into(db.decks).insert(
      DecksCompanion.insert(name: 'ann5000', createdAt: 1),
    );
    final stopwatch = Stopwatch()..start();
    final vectors = <Float32List>[];
    await db.transaction(() async {
      for (var i = 0; i < n; i++) {
        final v = unitVec(i);
        vectors.add(v);
        final noteId = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"q$i","back":"a$i"}',
            source: 'ann-scale',
            createdAt: 1,
            updatedAt: 1,
          ),
        );
        await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 2,
            due: 1,
            embedding: Value(vecBytes(v)),
            embeddingModelVersion: const Value(EmbeddingIndexer.modelVersion),
          ),
        );
      }
    });
    // ignore: avoid_print
    print('[ANN5000] seed_ms=${stopwatch.elapsedMilliseconds} n=$n');

    final store = AnnIndexStore(db);
    expect(store.shouldBuild(deckId: deckId, cardCount: 4999), isFalse,
        reason: '4999 张仍低于 5000 阈值');
    expect(store.shouldBuild(deckId: deckId, cardCount: 5000), isTrue,
        reason: '达到 5000 张必须触发索引');

    final build = Stopwatch()..start();
    final index = await store.ensure(deckId: deckId, cardCount: n);
    build.stop();
    expect(index, isNotNull);
    expect(index!.hasIvf, isTrue);
    expect(index.length, n);
    expect(index.clusterCount, AnnConfig.clustersFor(n));
    // ignore: avoid_print
    print('[ANN5000] build_ms=${build.elapsedMilliseconds} '
        'clusters=${index.clusterCount} probe=${AnnConfig.probeClusters}');

    // 抽 20 条查询验证 top1 命中自身（随机高维 IVF 召回）。
    var hits = 0;
    const queries = 20;
    final lat = <int>[];
    for (var q = 0; q < queries; q++) {
      final i = q * (n ~/ queries);
      final sw = Stopwatch()..start();
      final top = index.topK(vectors[i], 1);
      sw.stop();
      lat.add(sw.elapsedMicroseconds);
      if (top.isNotEmpty && top.first.$1 == i + 1) hits++;
    }
    lat.sort();
    // ignore: avoid_print
    print('[ANN5000] recall@1=$hits/$queries '
        'p50_us=${lat[lat.length ~/ 2]} max_us=${lat.last}');
    expect(hits / queries, greaterThan(0.8));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
