import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/features/ai/ann_index.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';

/// 造一个单位向量：用确定性伪随机，避免测试每次跑都不一样。
Float32List vec(int seed) {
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
  test('少卡时不建倒排，仍能给出正确排序', () async {
    final ids = [1, 2, 3];
    final vectors = [vec(1), vec(2), vec(3)];
    final index = await AnnIndex.build(
      deckId: 7,
      cardIds: ids,
      vectors: vectors,
      trainInIsolate: false,
    );
    expect(index.hasIvf, isFalse, reason: '低于 8 张不值得聚类');
    final hits = index.topK(vectors[1], 2);
    expect(hits.first.$1, 2, reason: '查询向量本身排第一');
    expect(hits.first.$2, closeTo(1.0, 1e-5));
  });

  test('大集合建 IVF 后召回仍能找到最近邻', () async {
    const n = 400;
    final ids = [for (var i = 0; i < n; i++) i + 1];
    final vectors = [for (var i = 0; i < n; i++) vec(i)];
    final index = await AnnIndex.build(
      deckId: 1,
      cardIds: ids,
      vectors: vectors,
      trainInIsolate: false,
    );
    expect(index.hasIvf, isTrue);
    expect(index.clusterCount, greaterThanOrEqualTo(8));

    // 用已有向量当查询：真值就是它自己；IVF 可能因为漏桶找不到，
    // 但 topK 至少要 90% 命中自己（随机高维下这是很强的要求）。
    var hits = 0;
    for (var i = 0; i < n; i++) {
      final top = index.topK(vectors[i], 1);
      if (top.isNotEmpty && top.first.$1 == ids[i]) hits++;
    }
    expect(hits / n, greaterThan(0.9));
  });

  test('查询向量落在空桶时退回全扫，不返回空', () async {
    const n = 40;
    final ids = [for (var i = 0; i < n; i++) i + 1];
    final vectors = [for (var i = 0; i < n; i++) vec(i)];
    final index = await AnnIndex.build(
      deckId: 1,
      cardIds: ids,
      vectors: vectors,
      trainInIsolate: false,
    );
    // 一个和所有卡都反方向的查询：任何桶都可能空，但必须给出结果。
    final opposite = Float32List(BgeEmbedder.dimension);
    for (var i = 0; i < opposite.length; i++) {
      opposite[i] = -vectors[0][i];
    }
    final hits = index.topK(opposite, 3);
    expect(hits, isNotEmpty);
  });

  test('k 超过总数时只返回已有的那些', () async {
    final index = await AnnIndex.build(
      deckId: 1,
      cardIds: [10, 11],
      vectors: [vec(10), vec(11)],
      trainInIsolate: false,
    );
    expect(index.topK(vec(10), 99).length, 2);
  });

  test('空索引不会崩，返回空表', () async {
    final index = await AnnIndex.build(
      deckId: 1,
      cardIds: const [],
      vectors: const [],
      trainInIsolate: false,
    );
    expect(index.topK(vec(1), 5), isEmpty);
  });

  test('簇数与探测数在配置范围内', () async {
    expect(AnnConfig.clustersFor(4000), inInclusiveRange(8, 64));
    expect(AnnConfig.clustersFor(500), inInclusiveRange(8, 64));
    expect(AnnConfig.clustersFor(100000), 64);
    expect(AnnConfig.cardThreshold, 5000);
    expect(AnnConfig.latencyThresholdMs, 100);
  });
}
