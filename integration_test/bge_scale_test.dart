// P1-7 真实 bge 语义向量 5000 卡规模验证。
//
// 与 ann_scale_test（5200 条合成随机向量）的区别：这里 5000 张卡全部用真实
// bge-small-zh-int8 模型生成 512 维语义向量，走生产同一条补齐路径
// EmbeddingIndexer.syncPending() → AnnIndexStore.ensure()（5000 阈值自动建 IVF）
// → VectorRecall.topK()；前 25 张是语义基准卡（查询与卡面措辞不同），
// 其余 4975 条来自仓库文档/注释的自然语句。
//
// 不读取设备用户库（全部 in-memory），不碰 V35test。
// 运行：flutter test integration_test/bge_scale_test.dart -d <deviceId>
// ignore_for_file: lines_longer_than_80_chars
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ann_index.dart';
import 'package:paper_space/features/ai/ann_index_store.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';
import 'package:paper_space/features/ai/embedding_index.dart';
import 'package:paper_space/features/ai/vector_recall.dart';

import 'bge_eval_corpus.dart';

int _pct(List<int> values, double p) {
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * p).round()];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('真实 bge 语义向量 5000 卡：补齐 → IVF 阈值 → 语义召回', (tester) async {
    expect(bgeGoldenCards.length, 25);
    expect(bgeGoldenQueries.length, 25);
    expect(bgeGoldenCards.length + bgeEvalCorpus.length, 5000);

    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final ms = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.decks).insert(
      DecksCompanion.insert(id: const Value(1), name: 'bge5000', createdAt: ms),
    );

    // 1) 5000 张卡：前 25 张是语义基准卡，其余来自仓库语料。
    final swSeed = Stopwatch()..start();
    final texts = <String>[];
    await db.transaction(() async {
      for (var i = 0; i < 5000; i++) {
        final String front;
        final String back;
        if (i < bgeGoldenCards.length) {
          final (f, b) = bgeGoldenCards[i];
          front = f;
          back = b;
        } else {
          front = bgeEvalCorpus[i - bgeGoldenCards.length];
          back = '';
        }
        // 走 jsonEncode：语料里可能含引号/反斜杠/换行，手拼会落成空文本（上一轮 9 张）。
        final fields = jsonEncode(<String, String>{
          'front': front,
          'back': back,
        });
        texts.add(cardTextForEmbedding(modelType: 'basic', fieldsJson: fields, tagsJson: '[]'));
        final noteId = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'basic',
            fieldsJson: fields,
            source: 'bge5000',
            createdAt: ms,
            updatedAt: ms,
          ),
        );
        await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: 1,
            ord: 0,
            state: 0,
            due: ms,
          ),
        );
      }
    });
    swSeed.stop();
    // ignore: avoid_print
    print('[BGE5000] seed_ms=${swSeed.elapsedMilliseconds} n=5000');

    // 2) 模型加载 + 生产补齐路径（真实 bge 推理 5000 次并写回 cards.embedding）。
    final swLoad = Stopwatch()..start();
    final embedder = await BgeEmbedder.instance();
    swLoad.stop();
    for (var i = 0; i < 3; i++) {
      await embedder.embed('线粒体是细胞的能量工厂');
    }
    // ignore: avoid_print
    print('[BGE5000] load_ms=${swLoad.elapsedMilliseconds}');

    final indexer = EmbeddingIndexer(db);
    expect(await indexer.pendingCount(), 5000);
    final swSync = Stopwatch()..start();
    final synced = await indexer.syncPending(maxCards: 5000);
    swSync.stop();
    expect(synced, 5000);
    expect(await indexer.pendingCount(), 0);
    // ignore: avoid_print
    print('[BGE5000] embed_5000_ms=${swSync.elapsedMilliseconds} '
        'ms_per_card=${(swSync.elapsedMilliseconds / 5000).toStringAsFixed(2)}');

    // 3) 5000 阈值自动建 IVF（生产同一个 AnnIndexStore）。
    final store = AnnIndexStore(db);
    final swBuild = Stopwatch()..start();
    final index = await store.ensure(deckId: 1, cardCount: 5000);
    swBuild.stop();
    expect(index, isNotNull, reason: '5000 张达到 cardThreshold，必须建索引');
    expect(index!.hasIvf, isTrue);
    expect(index.length, 5000);
    expect(index.clusterCount, AnnConfig.clustersFor(5000));
    expect(index.skipped, 0);
    // ignore: avoid_print
    print('[BGE5000] index_build_ms=${swBuild.elapsedMilliseconds} '
        'clusters=${index.clusterCount} probe=${AnnConfig.probeClusters} skipped=${index.skipped}');

    // 4) 语义基准召回：走生产 VectorRecall（含查询 embedding + 阈值 + 相对门槛）。
    final recall = VectorRecall(db, index: store);
    final recallLat = <int>[];
    var top1 = 0;
    var inTop5 = 0;
    final misses = <String>[];
    for (var i = 0; i < bgeGoldenQueries.length; i++) {
      final expectedId = i + 1;
      final sw = Stopwatch()..start();
      final hits = await recall.topK(deckId: 1, query: bgeGoldenQueries[i], k: 5);
      sw.stop();
      recallLat.add(sw.elapsedMicroseconds);
      if (hits.isNotEmpty && hits.first.cardId == expectedId) top1++;
      if (hits.any((h) => h.cardId == expectedId)) {
        inTop5++;
      } else {
        misses.add(bgeGoldenQueries[i]);
      }
    }
    // ignore: avoid_print
    print('[BGE5000] golden_top1=$top1/25 golden_top5=$inTop5/25 misses=$misses');
    // ignore: avoid_print
    print('[BGE5000] recall_ms p50=${(_pct(recallLat, 0.5) / 1000).toStringAsFixed(1)} '
        'max=${(_pct(recallLat, 1.0) / 1000).toStringAsFixed(1)}');
    // 实测：华为 DBY-W09 2026-12-17（probe=3、旧采样）golden top1/top5 = 14/25；
    // Pixel8_API36 AVD 2026-12-17 调参后（probe=6、等距采样 + 等距初始化）
    // golden top1/top5 = 21/25（同语料暴力 top1=25/25）。
    // 真机调参后尚未复跑；这里按 AVD 实测锁 18 的退化下限（低于即疑回归）。
    expect(inTop5, greaterThanOrEqualTo(18),
        reason: 'AVD 实测 21/25（probe=6）；低于 18 表示明显退化');

    // 5) 自召回（索引是否漏掉自己）：均匀抽 100 张卡，用各自向量查 top1。
    final allVecs = <Float32List>[];
    final allIds = <int>[];
    final rows = await db
        .customSelect('SELECT id, embedding FROM cards ORDER BY id')
        .get();
    for (final row in rows) {
      allVecs.add(EmbeddingIndexer.fromBytes(row.read<Uint8List?>('embedding'))!);
      allIds.add(row.read<int>('id'));
    }
    expect(allVecs.length, 5000);
    var selfHits = 0;
    for (var s = 0; s < 100; s++) {
      final i = s * 50;
      final top = index.topK(allVecs[i], 1);
      if (top.isNotEmpty && top.first.$1 == allIds[i]) selfHits++;
    }
    // ignore: avoid_print
    print('[BGE5000] self_recall=$selfHits/100');
    expect(selfHits, 100, reason: 'IVF probe=6 下查询自身向量应全部 top1 返回自己');

    // 6) 索引 vs 暴力：同一批查询向量，测单次 topK 耗时。
    final qvecs = <Float32List>[];
    final embedLat = <int>[];
    for (final q in bgeGoldenQueries) {
      final sw = Stopwatch()..start();
      qvecs.add(await embedder.embed(q));
      sw.stop();
      embedLat.add(sw.elapsedMicroseconds);
    }
    // warmup
    for (var i = 0; i < qvecs.length; i++) {
      index.topK(qvecs[i], 5);
    }
    final idxLat = <int>[];
    for (var round = 0; round < 4; round++) {
      for (var i = 0; i < qvecs.length; i++) {
        final sw = Stopwatch()..start();
        index.topK(qvecs[i], 5);
        sw.stop();
        idxLat.add(sw.elapsedMicroseconds);
      }
    }
    final swBrute = Stopwatch()..start();
    var bruteHits = 0;
    for (var qi = 0; qi < qvecs.length; qi++) {
      final qv = qvecs[qi];
      var best = -2.0;
      var bestIdx = -1;
      for (var j = 0; j < allVecs.length; j++) {
        final dot = cosine(qv, allVecs[j]);
        if (dot > best) {
          best = dot;
          bestIdx = j;
        }
      }
      if (bestIdx == qi) bruteHits++;
    }
    swBrute.stop();
    // ignore: avoid_print
    print('[BGE5000] query_embed_ms p50=${(_pct(embedLat, 0.5) / 1000).toStringAsFixed(1)} '
        'max=${(_pct(embedLat, 1.0) / 1000).toStringAsFixed(1)}');
    // ignore: avoid_print
    print('[BGE5000] index_topk_us p50=${_pct(idxLat, 0.5)} max=${_pct(idxLat, 1.0)}');
    // ignore: avoid_print
    print('[BGE5000] brute_25q_ms=${swBrute.elapsedMilliseconds} '
        'avg_ms=${(swBrute.elapsedMilliseconds / 25).toStringAsFixed(1)} brute_top1=$bruteHits/25');

    final bytes = 5000 * BgeEmbedder.dimension * 4;
    // ignore: avoid_print
    print('[BGE5000] embedding_bytes=$bytes (${(bytes / 1024 / 1024).toStringAsFixed(2)}MB)');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
