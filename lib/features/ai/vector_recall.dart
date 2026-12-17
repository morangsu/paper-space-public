import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import 'ann_index.dart';
import 'ann_index_store.dart';
import 'bge_embedder.dart';
import 'embedding_index.dart';

/// 向量召回（ADR-001 决策 B；v3.5 加了 ANN 索引）。
///
/// 只在"有索引"时工作；任何一步失败都返回空列表，由调用方回退到关键词召回。
/// 召回挂掉不该让用户问不了话——这是刻意的降级设计。
class VectorRecall {
  VectorRecall(this._db, {AnnIndexStore? index})
    : _index = index ?? AnnIndexStore(_db);

  final AppDatabase _db;

  /// v3.5：索引缓存。没到阈值时它返回 null，这里照旧暴力扫。
  final AnnIndexStore _index;

  /// 相似度下限：低于它宁可不召回。
  ///
  /// 实测（bge-small-zh int8，20 组"查询×卡"配对）：
  ///   相关对 0.394 / 0.604 / 0.744 / 0.492 / 0.597（均值 0.566）
  ///   无关对 0.201–0.467（均值 0.302，最坏 0.467）
  /// 取 0.45：无关混入从 3/20 降到 1/20，只丢掉最边缘的一条相关对。
  /// 原来写 0.38 太松——真机就召回了「欧姆定律」去回答「细胞靠什么供能」。
  static const minScore = 0.45;

  /// 相对门槛：低于"第一名 - 该值"的结果一并丢掉。
  ///
  /// 只卡绝对分是不够的：一个问题常有 2–3 张卡都过 0.45，
  /// 但第 3 名往往只是词汇碰巧接近。要求它离第 1 名不太远才留下来。
  static const relativeMargin = 0.12;

  Future<List<ScoredCard>> topK({
    required int deckId,
    required String query,
    int k = 5,
    double? minScore,
  }) async {
    final text = query.trim();
    if (text.isEmpty || deckId <= 0) return const [];

    final rows = await _db
        .customSelect(
          'SELECT id, embedding FROM cards '
          ' WHERE deck_id = ? AND deleted_at IS NULL '
          '   AND embedding IS NOT NULL AND embedding_model_version = ?',
          variables: [
            Variable.withInt(deckId),
            Variable.withString(EmbeddingIndexer.modelVersion),
          ],
          readsFrom: {_db.cards},
        )
        .get();
    if (rows.isEmpty) return const [];

    final BgeEmbedder embedder;
    final Float32List qv;
    try {
      embedder = await BgeEmbedder.instance();
      qv = await embedder.embed(text);
    } catch (e) {
      // 模型没就绪（首次加载失败、ONNX 原生库缺失）就走关键词兜底。
      if (kDebugMode) debugPrint('[bge] recall skipped: $e');
      return const [];
    }

    final floorScore = minScore ?? VectorRecall.minScore;

    // v3.5：先看有没有索引；没有就暴力扫，并记下耗时——
    // 连读慢到超过阈值，下一次就会触发建索引（契约 §2.17 第二个条件）。
    final index = await _index.ensure(deckId: deckId, cardCount: rows.length);
    final scored = <ScoredCard>[];
    if (index != null) {
      // 索引只给候选与分数，阈值/相对门槛仍然在这里判定——
      // 门槛语义只该有一处，拆开就一定会不一致。
      final hits = index.topK(qv, rows.length);
      for (final (cardId, score) in hits) {
        if (score < floorScore) continue;
        scored.add(ScoredCard(cardId, score));
      }
    } else {
      final scanWatch = Stopwatch()..start();
      for (final row in rows) {
        final v = EmbeddingIndexer.fromBytes(row.read<Uint8List?>('embedding'));
        if (v == null) continue; // 维度不符（旧模型残留），跳过即可
        final s = cosine(qv, v);
        if (s < floorScore) continue;
        scored.add(ScoredCard(row.read<int>('id'), s));
      }
      scored.sort((a, b) => b.score.compareTo(a.score));
      scanWatch.stop();
      // 只计暴力扫描本身：查库和查询 embedding 在慢机上本身就能到 100ms，
      // 从进 topK 就开表会把「模型加载慢」误算成「暴力扫超过阈值」而提前建索引。
      _index.noteBruteLatency(deckId, scanWatch.elapsedMilliseconds);
    }
    if (scored.isEmpty) return const [];
    // 相对门槛：只留与第一名差距在 relativeMargin 内的。
    final floor = scored.first.score - relativeMargin;
    final kept = scored.where((s) => s.score >= floor).toList();
    return kept.length > k ? kept.sublist(0, k) : kept;
  }

  /// 重建某科索引（设置页「重建向量索引」）。
  Future<AnnIndex?> rebuildIndex(int deckId) => _index.rebuild(deckId: deckId);

  /// 后台预建所有已到卡量阈值的科：补齐向量结束后调用。
  Future<void> prewarmEligible() => _index.warmEligible();

  /// 判断某科当前是暴力扫还是走索引（诊断展示用）。
  String modeFor(int deckId) {
    final cached = _index.cached(deckId);
    return cached == null ? 'brute' : (cached.hasIvf ? 'ivf' : 'brute');
  }
}

/// 一条带相似度的召回结果。
class ScoredCard {
  const ScoredCard(this.cardId, this.score);

  final int cardId;
  final double score;
}
