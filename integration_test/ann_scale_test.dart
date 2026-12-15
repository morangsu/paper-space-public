// P1-7 真机规模验证：5200 条向量（> AnnConfig.cardThreshold 5000）建 IVF 索引，
// 测 build 时长、topK 单次耗时与召回（命中自己 / 对照暴力扫描）。
// 不读取设备用户库，不碰 V35test；纯内存合成向量。
// 运行：flutter test integration_test/ann_scale_test.dart -d <deviceId>
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paper_space/features/ai/ann_index.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';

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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('5200 条向量真机建 IVF 索引并量召回', (tester) async {
    const n = 5200;
    final ids = [for (var i = 0; i < n; i++) i + 1];
    final vectors = [for (var i = 0; i < n; i++) vec(i)];

    final swBuild = Stopwatch()..start();
    final index = await AnnIndex.build(
      deckId: 1,
      cardIds: ids,
      vectors: vectors,
      trainInIsolate: true,
    );
    swBuild.stop();
    expect(index.hasIvf, isTrue);
    // ignore: avoid_print
    print('[ANN] n=$n build_ms=${swBuild.elapsedMilliseconds} '
        'clusters=${index.clusterCount} probe=${AnnConfig.probeClusters}');

    // 召回：抽 200 条查询，看索引 top1 是否就是它自己（真值）。
    const queries = 200;
    var hits = 0;
    final lat = <int>[];
    for (var q = 0; q < queries; q++) {
      final i = q * (n ~/ queries);
      final sw = Stopwatch()..start();
      final top = index.topK(vectors[i], 1);
      sw.stop();
      lat.add(sw.elapsedMicroseconds);
      if (top.isNotEmpty && top.first.$1 == ids[i]) hits++;
    }
    lat.sort();
    // ignore: avoid_print
    print('[ANN] recall@1=${(hits / queries * 100).toStringAsFixed(1)}% '
        '($hits/$queries) top1_us p50=${lat[lat.length ~/ 2]} max=${lat.last}');

    // 对照：暴力扫描同 200 条（自己算 dot）。
    final swBrute = Stopwatch()..start();
    for (var q = 0; q < queries; q++) {
      final i = q * (n ~/ queries);
      final query = vectors[i];
      var best = -1.0;
      var bestId = -1;
      for (var j = 0; j < n; j++) {
        var dot = 0.0;
        final base = j * BgeEmbedder.dimension;
        for (var d = 0; d < BgeEmbedder.dimension; d++) {
          dot += vectors[j][d] * query[d];
        }
        if (dot > best) {
          best = dot;
          bestId = ids[j];
        }
      }
      expect(bestId, isPositive);
    }
    swBrute.stop();
    // ignore: avoid_print
    print('[ANN] brute_${queries}q_ms=${swBrute.elapsedMilliseconds}');

    expect(hits / queries, greaterThan(0.9),
        reason: 'IVF 3 簇探测在 5200 规模下 top1 召回应 ≥90%');
  });
}
