import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import 'bge_embedder.dart';
import 'embedding_index.dart';

/// 向量召回（ADR-001 决策 B）：给定问题，返回最相近的卡片 id。
///
/// 只在"有索引"时工作；任何一步失败都返回空列表，由调用方回退到关键词召回。
/// 召回挂掉不该让用户问不了话——这是刻意的降级设计。
class VectorRecall {
  VectorRecall(this._db);

  final AppDatabase _db;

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

    final scored = <ScoredCard>[];
    for (final row in rows) {
      final v = EmbeddingIndexer.fromBytes(row.read<Uint8List?>('embedding'));
      if (v == null) continue; // 维度不符（旧模型残留），跳过即可
      final s = cosine(qv, v);
      if (s < (minScore ?? VectorRecall.minScore)) continue;
      scored.add(ScoredCard(row.read<int>('id'), s));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    if (scored.isEmpty) return const [];
    // 相对门槛：只留与第一名差距在 relativeMargin 内的。
    final floor = scored.first.score - relativeMargin;
    final kept = scored.where((s) => s.score >= floor).toList();
    return kept.length > k ? kept.sublist(0, k) : kept;
  }
}

/// 一条带相似度的召回结果。
class ScoredCard {
  const ScoredCard(this.cardId, this.score);

  final int cardId;
  final double score;
}
