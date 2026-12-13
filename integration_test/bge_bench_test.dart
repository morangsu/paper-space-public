// 真机量测 bge-small-zh int8 的加载与推理耗时、语义召回质量。
//
// 运行：flutter test integration_test/bge_bench_test.dart -d <deviceId>
// 输出直接打到宿主控制台，不依赖 logcat。
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:paper_space/features/ai/bge_embedder.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bge 真机基准', (tester) async {
    final swLoad = Stopwatch()..start();
    final embedder = await BgeEmbedder.instance();
    swLoad.stop();
    // ignore: avoid_print
    print('[BGE] load_ms=${swLoad.elapsedMilliseconds}');

    const sample = '线粒体是细胞的能量工厂';
    // 预热 3 次，避免把首次 JIT / 内存分配算进耗时。
    for (var i = 0; i < 3; i++) {
      await embedder.embed(sample);
    }

    final times = <int>[];
    for (var i = 0; i < 10; i++) {
      final t = Stopwatch()..start();
      await embedder.embed(sample);
      times.add(t.elapsedMicroseconds);
    }
    times.sort();
    // ignore: avoid_print
    print(
      '[BGE] infer_us median=${times[5]} min=${times.first} max=${times.last}',
    );

    const cards = [
      '线粒体是细胞的能量工厂，负责产生 ATP',
      '间隔重复通过逐渐拉长复习间隔来提高长期记忆保持率',
      '垃圾回收机制自动释放不再被引用的对象所占用的内存',
      '欧姆定律说明电压等于电流乘以电阻',
      '光合作用把光能转化为化学能储存在葡萄糖中',
    ];
    const queries = <(String, int)>[
      ('细胞的能量从哪里来', 0),
      ('怎么安排复习时间才能记得久', 1),
      ('程序怎么自动清理内存', 2),
      ('电压和电流有什么关系', 3),
      ('植物怎么把阳光变成养分', 4),
      ('细胞的供能结构是哪个', 0),
    ];

    final swVec = Stopwatch()..start();
    final vecs = <Float32List>[];
    for (final c in cards) {
      vecs.add(await embedder.embed(c));
    }
    swVec.stop();
    // ignore: avoid_print
    print(
      '[BGE] vectorize_${cards.length}_cards_ms=${swVec.elapsedMilliseconds}',
    );

    var ok = 0;
    for (final (q, expect) in queries) {
      final qv = await embedder.embed(q);
      var best = -1;
      var bestSim = -2.0;
      for (var i = 0; i < vecs.length; i++) {
        final sim = cosine(qv, vecs[i]);
        if (sim > bestSim) {
          bestSim = sim;
          best = i;
        }
      }
      final hit = best == expect;
      if (hit) ok++;
      // ignore: avoid_print
      print(
        '[BGE] ${hit ? "OK  " : "MISS"} $q -> #$best (${bestSim.toStringAsFixed(3)})',
      );
    }
    // ignore: avoid_print
    print('[BGE] recall=$ok/${queries.length}');

    expect(ok, greaterThanOrEqualTo(4));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
