import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../error/diagnostics.dart';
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

  /// deckId → 建索引时的卡片数与向量写入代次。
  ///
  /// 只看 cardCount 会漏掉「改卡后重新补齐、张数不变」的情况：
  /// 正文变了、向量也重算了，但 5000 张仍是 5000 张，旧索引就继续被用。
  /// 所以同时记 [EmbeddingIndexer.revisionFor]。
  final Map<int, int> _builtFor = {};
  final Map<int, int> _builtRevision = {};

  /// deckId → 上次暴力扫描的耗时；超过阈值就强制升级到索引。
  final Map<int, int> _lastBruteMs = {};

  /// deckId → 正在构建的索引；并发 ensure/warm 共享同一轮训练，不重复算。
  final Map<int, Future<AnnIndex?>> _building = {};

  /// deckId → 后台预建任务。与 [_building] 分开：预建进行中时召回不等待，
  /// 先走暴力扫，避免「后台建索引」又变成「首次提问卡几十秒」。
  final Map<int, Future<AnnIndex?>> _warming = {};

  AnnIndex? cached(int deckId) => _byDeck[deckId];

  bool isBuilding(int deckId) =>
      _building.containsKey(deckId) || _warming.containsKey(deckId);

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
    if (existing != null &&
        _builtFor[deckId] == cardCount &&
        _builtRevision[deckId] == EmbeddingIndexer.revisionFor(deckId)) {
      return existing;
    }
    // 后台预建中：不等待它（可能几十秒），返回 null 让调用方先暴力扫；
    // 预建完成后下一次召回自然用上索引。
    if (_warming.containsKey(deckId)) return null;
    final inflight = _building[deckId];
    if (inflight != null) return inflight;
    if (!force && !shouldBuild(deckId: deckId, cardCount: cardCount)) {
      return existing;
    }
    return _startBuild(deckId);
  }

  /// 后台预建：不阻塞调用方；同一科的并发请求共享一轮训练。
  ///
  /// 首次达到 5000 张时训练要几十秒（真机 5000 卡约 43–51s）。
  /// 如果等用户第一次提问才建，界面会无声卡住整段训练时间；
  /// 所以补齐完成后就在后台先建，用户提问时直接用已有索引。
  Future<AnnIndex?> warm({required int deckId, required int cardCount}) {
    final existing = _byDeck[deckId];
    if (existing != null &&
        _builtFor[deckId] == cardCount &&
        _builtRevision[deckId] == EmbeddingIndexer.revisionFor(deckId)) {
      return Future.value(existing);
    }
    final inflight = _building[deckId] ?? _warming[deckId];
    if (inflight != null) return inflight;
    if (!shouldBuild(deckId: deckId, cardCount: cardCount)) {
      return Future.value(existing);
    }
    final future = rebuild(deckId: deckId);
    _warming[deckId] = future;
    return future.whenComplete(() {
      if (identical(_warming[deckId], future)) _warming.remove(deckId);
    });
  }

  /// 后台预建「已到阈值」的科目：补齐向量之后调用。
  ///
  /// 只对达到 [AnnConfig.cardThreshold] 的科目预建（延迟阈值触发的那条路
  /// 仍然留给真正的那次暴力扫描）；失败只记诊断，不影响补齐本身。
  Future<void> warmEligible() async {
    try {
      final rows = await _db
          .customSelect(
            'SELECT deck_id, COUNT(*) AS c FROM cards '
            ' WHERE deleted_at IS NULL AND embedding IS NOT NULL '
            '   AND embedding_model_version = ? GROUP BY deck_id',
            variables: [Variable.withString(EmbeddingIndexer.modelVersion)],
            readsFrom: {_db.cards},
          )
          .get();
      for (final row in rows) {
        final deckId = row.read<int>('deck_id');
        final count = row.read<int>('c');
        if (count < AnnConfig.cardThreshold) continue;
        try {
          await warm(deckId: deckId, cardCount: count);
        } on Object catch (e) {
          // 单科预建失败不挡其他科；下次召回会按正常路径重建。
          diagnostics.record(e, source: 'annIndexWarm');
        }
      }
    } on Object catch (e) {
      diagnostics.record(e, source: 'annIndexWarm');
    }
  }

  Future<AnnIndex?> _startBuild(int deckId) {
    final future = rebuild(deckId: deckId);
    _building[deckId] = future;
    return future.whenComplete(() {
      if (identical(_building[deckId], future)) _building.remove(deckId);
    });
  }

  /// 无条件重建一科的索引（设置页「重建向量索引」也走它）。
  Future<AnnIndex?> rebuild({required int deckId}) async {
    // 先记代次再读库：训练期间若有向量写回，代次变化要让这次结果立刻视为过期。
    final builtRevision = EmbeddingIndexer.revisionFor(deckId);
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
      _builtRevision.remove(deckId);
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
      _builtRevision.remove(deckId);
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
    _builtRevision[deckId] = builtRevision;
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
    _builtRevision.clear();
    _lastBruteMs.clear();
    _building.clear();
    _warming.clear();
  }
}
