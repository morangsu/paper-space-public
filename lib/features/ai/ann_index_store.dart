import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import 'ann_index.dart';
import 'embedding_index.dart';

/// 单科索引的持有与失效（v3.5）。
///
/// 生命周期：**进程内缓存**，不落盘。理由——
///   * 索引全由 cards.embedding 推导，落盘只会引入「库变了索引没变」的
///     一致性问题，而重建一次在真机上只要几百毫秒；
///   * 契约只要求「启动时检测卡量，超阈值自动建索引」，没要求持久化。
///
/// 失效规则：卡片有增删改（dataRevision 自增）后第一次召回就重建。
class AnnIndexStore {
  AnnIndexStore(this._db);

  final AppDatabase _db;

  /// deckId → 索引。
  final Map<int, AnnIndex> _byDeck = {};

  /// deckId → 建索引时的卡片数（判断要不要因为增删重建）。
  final Map<int, int> _builtFor = {};

  /// deckId → 上次暴力扫描的耗时；超过阈值就强制升级到索引。
  final Map<int, int> _lastBruteMs = {};

  AnnIndex? cached(int deckId) => _byDeck[deckId];

  /// 该不该给这科建索引（契约 §2.17 的两个触发条件）。
  bool shouldBuild({required int deckId, required int cardCount}) {
    if (cardCount >= AnnConfig.cardThreshold) return true;
    final bruteMs = _lastBruteMs[deckId];
    return bruteMs != null && bruteMs > AnnConfig.latencyThresholdMs;
  }

  /// 记一次暴力扫描耗时（没索引时调用，用来触发延迟阈值）。
  void noteBruteLatency(int deckId, int ms) {
    _lastBruteMs[deckId] = ms;
  }

  /// 取或建。返回 null 表示这科还没到建索引的必要（调用方继续暴力扫）。
  Future<AnnIndex?> ensure({
    required int deckId,
    required int cardCount,
    bool force = false,
  }) async {
    final existing = _byDeck[deckId];
    if (existing != null && _builtFor[deckId] == cardCount) return existing;
    if (!force && !shouldBuild(deckId: deckId, cardCount: cardCount)) {
      return existing;
    }
    final built = await rebuild(deckId: deckId);
    return built;
  }

  /// 无条件重建一科的索引（设置页「重建向量索引」也走它）。
  Future<AnnIndex?> rebuild({required int deckId}) async {
    final rows = await _db
        .customSelect(
          'SELECT id, embedding FROM cards '
          ' WHERE deck_id = ? AND deleted_at IS NULL '
          '   AND embedding IS NOT NULL AND embedding_model_version = ?'
          ' ORDER BY id',
          variables: [
            Variable.withInt(deckId),
            Variable.withString(EmbeddingIndexer.modelVersion),
          ],
          readsFrom: {_db.cards},
        )
        .get();
    if (rows.isEmpty) {
      _byDeck.remove(deckId);
      _builtFor.remove(deckId);
      return null;
    }

    final ids = <int>[];
    final vectors = <Float32List>[];
    for (final row in rows) {
      final v = EmbeddingIndexer.fromBytes(row.read<Uint8List?>('embedding'));
      // 维度不符（旧模型残留）的跳过；它 recall 时同样会被跳过。
      if (v == null) continue;
      ids.add(row.read<int>('id'));
      vectors.add(v);
    }
    if (ids.isEmpty) {
      _byDeck.remove(deckId);
      _builtFor.remove(deckId);
      return null;
    }

    // 跳过的张数要按**整科卡数**算，不能在循环里数：
    // 上面那条 SQL 已经把「没有 embedding」的行过滤掉了，那些卡根本进不了循环，
    // 在循环里增量会永远是 0——真机上就出现过「库里 9 张、界面说 7 张」而无解释。
    final totalRow = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM cards WHERE deck_id = ? AND deleted_at IS NULL',
          variables: [Variable.withInt(deckId)],
          readsFrom: {_db.cards},
        )
        .getSingle();
    final skipped = totalRow.read<int>('c') - ids.length;

    final index = await AnnIndex.build(
      deckId: deckId,
      cardIds: ids,
      vectors: vectors,
      skipped: skipped,
    );
    _byDeck[deckId] = index;
    _builtFor[deckId] = ids.length;
    if (kDebugMode) {
      debugPrint(
        '[ann] deck $deckId: ${ids.length} cards'
        '${skipped > 0 ? ' ($skipped skipped)' : ''}, '
        '${index.hasIvf ? index.clusterCount : 0} clusters, '
        '${index.buildMs}ms',
      );
    }
    return index;
  }

  /// 全部清掉（恢复备份后用它，避免拿旧索引答新库）。
  void clear() {
    _byDeck.clear();
    _builtFor.clear();
    _lastBruteMs.clear();
  }
}
