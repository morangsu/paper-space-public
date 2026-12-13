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
  /// 真机实测六条查询的命中相似度在 0.45–0.71 之间，
  /// 无关卡片一般低于 0.35；取 0.38 留一点余量又不至于塞垃圾。
  static const minScore = 0.38;

  Future<List<ScoredCard>> topK({
    required int deckId,
    required String query,
    int k = 5,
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
      if (s < minScore) continue;
      scored.add(ScoredCard(row.read<int>('id'), s));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.length > k ? scored.sublist(0, k) : scored;
  }
}

/// 一条带相似度的召回结果。
class ScoredCard {
  const ScoredCard(this.cardId, this.score);

  final int cardId;
  final double score;
}
