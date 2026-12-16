import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'bge_embedder.dart';

/// v3.5 契约 §2.17 的阈值。**可配置常量，不写死**——
/// 换机型/换模型后这两个数都要能单独调，所以放一个类里，不散在调用点。
class AnnConfig {
  const AnnConfig._();

  /// 卡量超过它就建索引。低于此值暴力扫描更快（建索引反而要多花时间）。
  static const cardThreshold = 5000;

  /// 单次召回超过这个毫秒数就升级到索引（契约给的第二个触发条件）。
  static const latencyThresholdMs = 100;

  /// 聚类数：约为 sqrt(n) 的经验值，夹在 8–64 之间。
  static int clustersFor(int cardCount) {
    final raw = math.sqrt(cardCount).round();
    return raw.clamp(8, 64);
  }

  /// 每次查询探几个簇。
  ///
  /// 实测（真实 bge 向量 5000 卡，固定语料，host 复算）：probe=3 时
  /// 语义基准 top1 14/25（同语料暴力 25/25），probe=6 升到 22/25；
  /// 每多探 1 个簇多扫约 70 张卡（64 簇下每簇约 78 张）。
  static const probeClusters = 6;

  /// 训练质心时最多抽多少样本：全量训 5000×32×512×8 次乘加在手机上太慢，
  /// 抽 2000 条已经够把簇心摆到正确的位置。
  static const trainSampleLimit = 2000;

  /// k-means 迭代轮数。8 轮之后簇心基本不动了。
  static const trainIterations = 8;
}

/// 索引构建结果（设置页「重建向量索引」与诊断用）。
class AnnStats {
  const AnnStats({
    required this.deckId,
    required this.cardCount,
    required this.clusterCount,
    required this.builtAt,
    required this.buildMs,
    required this.mode,
  });

  final int deckId;
  final int cardCount;
  final int clusterCount;
  final DateTime builtAt;
  final int buildMs;

  /// brute = 没到阈值，仍在暴力扫；ivf = 已建倒排索引。
  final String mode;

  bool get useIndex => mode == 'ivf';
}

/// 单科的向量索引（v3.5）。
///
/// 两层收益，都是真机上量出来的瓶颈：
///   1. **解码缓存**：以前每次召回都把每张卡的 blob 解成 Float32List。
///      512 维 × 5000 张 = 256 万次 getFloat32，这才是慢的主因。
///      索引把解码后的连续 Float32List 留在内存里，只解一次。
///   2. **IVF 倒排**：按簇心把向量分桶，查询只扫最近几个桶。
///
/// 为什么选 IVF 而不是 HNSW：HNSW 要维护多层图、插入/删除都复杂，
/// 而这里的集合是**整批重建**的（启动时一次），IVF 实现小、可测、无状态。
class AnnIndex {
  /// 私有具名参数不能叫 _vectors（下划线开头的具名参数在 Dart 里非法），
  /// 所以参数叫 matrix，再赋给字段。
  AnnIndex._({
    required this.deckId,
    required this.cardIds,
    required Float32List matrix,
    required this.clusterCount,
    Float32List? centroids,
    List<List<int>>? postings,
    required this.buildMs,
    this.skipped = 0,
  }) : _vectors = matrix,
       // ignore: prefer_initializing_formals
       _centroids = centroids,
       // ignore: prefer_initializing_formals
       _postings = postings;

  final int deckId;
  final List<int> cardIds;
  final int clusterCount;
  final int buildMs;

  /// 建索引时被跳过的卡片数：没有 embedding 或维度对不上（旧模型残留）。
  ///
  /// 必须能报出来：界面上只说「7 张卡」而库里其实有 9 张，
  /// 用户会以为索引漏卡；说清「跳过了 2 张没有可嵌入文本的」才是准话。
  final int skipped;

  /// 展平的 n×dim 行优先矩阵，每行已归一（bge 输出本来就是单位向量）。
  final Float32List _vectors;
  final Float32List? _centroids;
  final List<List<int>>? _postings;

  static const dimension = BgeEmbedder.dimension;

  int get length => cardIds.length;
  bool get hasIvf => _centroids != null && _postings != null;

  /// 用一批 (cardId, vector) 建索引。向量数少于 2 个时只缓存不算簇。
  ///
  /// [trainInIsolate] 让 k-means 跑在独立 isolate：5000 张的簇心训练
  /// 在主 isolate 上会掉帧，而它完全可以后台跑完再回来。
  static Future<AnnIndex> build({
    required int deckId,
    required List<int> cardIds,
    required List<Float32List> vectors,
    bool trainInIsolate = true,
    int skipped = 0,
  }) async {
    final sw = Stopwatch()..start();
    final n = cardIds.length;
    final flat = Float32List(n * dimension);
    for (var i = 0; i < n; i++) {
      final v = vectors[i];
      final base = i * dimension;
      for (var d = 0; d < dimension; d++) {
        flat[base + d] = v[d];
      }
    }

    if (n < 8) {
      sw.stop();
      return AnnIndex._(
        deckId: deckId,
        cardIds: cardIds,
        matrix: flat,
        clusterCount: 0,
        buildMs: sw.elapsedMilliseconds,
        skipped: skipped,
      );
    }

    final clusters = AnnConfig.clustersFor(n);
    // 训练和分桶都进后台 isolate：两段都是 5000×64×512 量级的乘加，
    // 分桶留在主 isolate 时，后台预建仍会掉帧、卡住用户操作。
    final Float32List centroids;
    final List<List<int>> postings;
    if (trainInIsolate) {
      final built = await Isolate.run(() {
        final c = _train(flat, n, clusters);
        final p = _assign(flat, n, c, clusters);
        return (c, p);
      });
      centroids = built.$1;
      postings = built.$2;
    } else {
      centroids = _train(flat, n, clusters);
      postings = _assign(flat, n, centroids, clusters);
    }
    sw.stop();
    return AnnIndex._(
      deckId: deckId,
      cardIds: cardIds,
      matrix: flat,
      clusterCount: clusters,
      centroids: centroids,
      postings: postings,
      buildMs: sw.elapsedMilliseconds,
      skipped: skipped,
    );
  }

  /// 返回 top-k（按点积降序）。不过滤阈值——阈值语义留在 VectorRecall，
  /// 否则召回的门槛规则会被拆到两个地方，改一处就会不一致。
  List<(int cardId, double score)> topK(Float32List query, int k) {
    if (k <= 0 || cardIds.isEmpty) return const [];
    final candidateIdx = <int>[];
    final centroids = _centroids;
    final postings = _postings;
    if (centroids != null && postings != null) {
      // 先给簇心打分，只扫最近的 probeClusters 个桶。
      final clusterScores = <(int, double)>[];
      for (var c = 0; c < clusterCount; c++) {
        clusterScores.add((c, _dot(centroids, c * dimension, query)));
      }
      clusterScores.sort((a, b) => b.$2.compareTo(a.$2));
      final probe = math.min(AnnConfig.probeClusters, clusterCount);
      for (var i = 0; i < probe; i++) {
        candidateIdx.addAll(postings[clusterScores[i].$1]);
      }
      // 桶里可能一个都没有（簇心漂了），那就退回全扫，宁可慢也别漏。
      if (candidateIdx.isEmpty) {
        for (var i = 0; i < cardIds.length; i++) {
          candidateIdx.add(i);
        }
      }
    } else {
      for (var i = 0; i < cardIds.length; i++) {
        candidateIdx.add(i);
      }
    }

    final scored = <(int, double)>[];
    for (final i in candidateIdx) {
      scored.add((cardIds[i], _dot(_vectors, i * dimension, query)));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.length > k ? scored.sublist(0, k) : scored;
  }

  double _dot(Float32List matrix, int base, Float32List q) {
    var sum = 0.0;
    for (var d = 0; d < dimension; d++) {
      sum += matrix[base + d] * q[d];
    }
    return sum;
  }

  /// k-means 训练簇心（等距初始化 + 固定轮数）。
  ///
  /// 纯函数、只碰传入的 TypedData，所以能直接丢进 Isolate.run。
  static Float32List _train(Float32List flat, int n, int clusters) {
    final dim = dimension;
    // 跨全库等距取 trainSampleLimit 条：旧写法按 n ~/ limit 步长实得
    // 2500 条（5000 张）而不是注释说的 2000 条，且不同规模下样本数漂移，
    // 簇心训练结果不稳定。这里固定取样上限，首尾都取到。
    final count = math.min(n, AnnConfig.trainSampleLimit);
    final samples = <int>[];
    if (count <= 1) {
      samples.add(0);
    } else {
      for (var i = 0; i < count; i++) {
        // 近似 linspace 并四舍五入：纯 floor 会把末尾样本挤靠前，
        // host 复算上四舍五入版在 25 条基准 top5 多召回 2 条。
        samples.add(
          ((i * (n - 1) + (count - 1) ~/ 2) ~/ (count - 1)).clamp(0, n - 1),
        );
      }
    }
    if (samples.length < clusters) {
      for (var i = 0; i < n && samples.length < clusters; i++) {
        if (!samples.contains(i)) samples.add(i);
      }
    }

    final centroids = Float32List(clusters * dim);
    // 初始质心：在样本里等距取 clusters 个，避免全挤在一个角上。
    for (var c = 0; c < clusters; c++) {
      final src = samples[c * (samples.length - 1) ~/ (clusters - 1)];
      final base = c * dim;
      for (var d = 0; d < dim; d++) {
        centroids[base + d] = flat[src * dim + d];
      }
    }

    final sums = Float64List(clusters * dim);
    final counts = Int32List(clusters);
    for (var iter = 0; iter < AnnConfig.trainIterations; iter++) {
      sums.fillRange(0, sums.length, 0);
      counts.fillRange(0, counts.length, 0);
      for (final idx in samples) {
        final base = idx * dim;
        var best = 0;
        var bestScore = -2.0;
        for (var c = 0; c < clusters; c++) {
          final cbase = c * dim;
          var dot = 0.0;
          for (var d = 0; d < dim; d++) {
            dot += flat[base + d] * centroids[cbase + d];
          }
          if (dot > bestScore) {
            bestScore = dot;
            best = c;
          }
        }
        counts[best]++;
        final sbase = best * dim;
        for (var d = 0; d < dim; d++) {
          sums[sbase + d] += flat[base + d];
        }
      }
      for (var c = 0; c < clusters; c++) {
        if (counts[c] == 0) continue;
        final cbase = c * dim;
        var norm = 0.0;
        for (var d = 0; d < dim; d++) {
          final v = sums[cbase + d] / counts[c];
          centroids[cbase + d] = v;
          norm += v * v;
        }
        // 归一：点积即余弦，和 bge 的向量口径一致。
        if (norm > 0) {
          final inv = 1 / math.sqrt(norm);
          for (var d = 0; d < dim; d++) {
            centroids[cbase + d] *= inv;
          }
        }
      }
    }
    return centroids;
  }

  static List<List<int>> _assign(
    Float32List flat,
    int n,
    Float32List centroids,
    int clusters,
  ) {
    final postings = [for (var c = 0; c < clusters; c++) <int>[]];
    for (var i = 0; i < n; i++) {
      final base = i * dimension;
      var best = 0;
      var bestScore = -2.0;
      for (var c = 0; c < clusters; c++) {
        final cbase = c * dimension;
        var dot = 0.0;
        for (var d = 0; d < dimension; d++) {
          dot += flat[base + d] * centroids[cbase + d];
        }
        if (dot > bestScore) {
          bestScore = dot;
          best = c;
        }
      }
      postings[best].add(i);
    }
    return postings;
  }
}
