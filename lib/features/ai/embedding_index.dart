import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../error/diagnostics.dart';
import 'bge_embedder.dart';

/// 向量索引（ADR-001 决策 B 的落地：卡片向量存在 cards.embedding 上）。
///
/// 分工：
/// - **写入侧**只负责把行标记成「脏」（embedding_model_version 置 NULL）；
///   不在这里算向量，避免用户保存卡片时等一次推理。
/// - **补齐侧**在首帧之后、由 [EmbeddingIndexer.syncPending] 批量算，
///   一次事务写回，随时可中断、可重跑。
///
/// 版本号写进 embedding_model_version：模型一换，旧向量自动视为过期，
/// 整库重建，不会出现「新旧向量混算相似度」那种静默错误。
class EmbeddingIndexer {
  EmbeddingIndexer(this._db, {Future<Float32List> Function(String text)? embed})
    : _embed = embed ?? _defaultEmbed;

  final AppDatabase _db;
  final Future<Float32List> Function(String text) _embed;

  static Future<Float32List> _defaultEmbed(String text) async {
    return (await BgeEmbedder.instance()).embed(text);
  }

  /// 当前模型版本标识。改模型/改池化方式都必须动这个串。
  static const modelVersion = 'bge-small-zh-int8@1';

  /// 单次补多少张卡就提交一次：手机单条推理约 12ms，
  /// 500 张大约 6s，拆成小批不至于让一次同步卡住整个事务太久。
  static const batchSize = 64;

  /// 单科向量写入代次：每写回某科一批 embedding 就 +1。
  ///
  /// 内存索引缓存（AnnIndexStore）靠它判断「卡数没变但向量变了」——
  /// 改卡后重新补齐，张数仍是 5000，只看 cardCount 会继续用旧索引。
  /// 按科记：补另一科不该让这一科的 IVF 索引失效重建。
  static final Map<int, int> _deckRevisions = {};

  static int revisionFor(int deckId) => _deckRevisions[deckId] ?? 0;

  static void markDeckWritten(Iterable<int> deckIds) {
    for (final deckId in deckIds.toSet()) {
      _deckRevisions[deckId] = (_deckRevisions[deckId] ?? 0) + 1;
    }
  }

  // 进程内共享：启动补齐（main 里的 EmbeddingIndexer）、EmbeddingBootstrap
  // 与页面调用各拿各的实例，但同一个库只能有一轮补齐在跑，否则同一条卡会被算两遍。
  static Future<void>? _backfillInFlight;
  static bool _backfillAgain = false;

  /// 把指定卡片标记为待重建（写卡/改卡时调用，不阻塞调用方）。
  ///
  /// 只清版本号、**保留** embedding 字节：万一补齐那轮失败（模型加载不了、
  /// 推理异常），旧向量还在，召回顶多拿到略旧的结果，而不是整库失去召回。
  /// 召回查询按 embedding_model_version 过滤，过期向量不会被误用。
  Future<void> markDirty(Iterable<int> cardIds) async {
    final ids = cardIds.toList();
    if (ids.isEmpty) return;
    await (_db.update(_db.cards)..where((t) => t.id.isIn(ids))).write(
      const CardsCompanion(embeddingModelVersion: Value(null)),
    );
  }

  /// 待重建的卡片数量（设置页/诊断用）。
  Future<int> pendingCount() async {
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM cards '
          'WHERE deleted_at IS NULL '
          // 只看版本标记：空文本卡写完标记后 embedding 仍是 NULL，
          // 若再加 embedding IS NULL 会被永远当成待补齐。
          "AND (embedding_model_version IS NULL OR embedding_model_version IS NOT ?)",
          variables: [Variable.withString(modelVersion)],
        )
        .getSingle();
    return row.read<int>('c');
  }

  /// 批量补齐待重建的向量。返回本轮实际处理的卡片数。
  ///
  /// 失败（模型加载不了 / 推理异常）时**不抛**给 UI：向量索引是锦上添花，
  /// 挂了也不该影响复习。失败原因由调用方记进诊断环。
  Future<int> syncPending({int maxCards = 2000}) async {
    final rows = await _db
        .customSelect(
          'SELECT c.id, c.deck_id, n.fields_json, n.model_type, n.tags_json '
          '  FROM cards c JOIN notes n ON n.id = c.note_id '
          ' WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL '
          "   AND (c.embedding_model_version IS NULL OR c.embedding_model_version IS NOT ?) "
          ' LIMIT ?',
          variables: [
            Variable.withString(modelVersion),
            Variable.withInt(maxCards),
          ],
        )
        .get();
    if (rows.isEmpty) return 0;

    var done = 0;
    final pending = <(int, Float32List)>[];
    final touchedDecks = <int>{};

    Future<void> flush() async {
      if (pending.isEmpty) return;
      await _db.transaction(() async {
        for (final (id, vec) in pending) {
          await (_db.update(_db.cards)..where((t) => t.id.equals(id))).write(
            CardsCompanion(
              embedding: Value(_toBytes(vec)),
              embeddingModelVersion: const Value(modelVersion),
            ),
          );
        }
      });
      markDeckWritten(touchedDecks);
      touchedDecks.clear();
      done += pending.length;
      pending.clear();
    }

    for (final row in rows) {
      final text = cardTextForEmbedding(
        modelType: row.read<String>('model_type'),
        fieldsJson: row.read<String>('fields_json'),
        tagsJson: row.read<String>('tags_json'),
      );
      if (text.isEmpty) {
        // 空文本也要落标记，否则它每轮都会被重新选中，永远补不完。
        // 同时清掉旧向量：改卡把正文删空后，旧向量还在就会被索引误用。
        await (_db.update(
          _db.cards,
        )..where((t) => t.id.equals(row.read<int>('id')))).write(
          const CardsCompanion(
            embedding: Value(null),
            embeddingModelVersion: Value(modelVersion),
          ),
        );
        markDeckWritten([row.read<int>('deck_id')]);
        continue;
      }
      pending.add((row.read<int>('id'), await _embed(text)));
      touchedDecks.add(row.read<int>('deck_id'));
      if (pending.length >= batchSize) await flush();
    }
    await flush();
    // 这一轮全都是空文本（flush 没被调用）时也要记代次。
    if (touchedDecks.isNotEmpty) {
      markDeckWritten(touchedDecks);
      touchedDecks.clear();
    }
    if (kDebugMode) {
      debugPrint('[bge] synced $done cards');
    }
    return done;
  }

  /// 一轮把库里所有待补齐的卡补完（不受单次 [syncPending] 的 maxCards 限制）。
  ///
  /// 启动时只调一次 syncPending 会让 5000 张卡分 3 次启动才补完；
  /// 这里按批循环，直到 pendingCount 归零或某一轮毫无进展（防死循环）。
  Future<int> syncAllPending({int maxCards = 2000, int maxRounds = 100}) async {
    var total = 0;
    for (var round = 0; round < maxRounds; round++) {
      final before = await pendingCount();
      if (before == 0) break;
      final done = await syncPending(maxCards: maxCards);
      total += done;
      final after = await pendingCount();
      if (after == 0) break;
      if (after >= before && done == 0) break;
    }
    return total;
  }

  /// 后台补齐入口：并发调用合并成一轮，失败只记诊断不抛。
  ///
  /// 应用内数据变化（编辑、导入、同步、恢复）后由 [EmbeddingBootstrap] 触发，
  /// 避免新卡/改过的卡要等下一次冷启动才拿到向量。
  Future<void> requestBackfill() async {
    final inFlight = _backfillInFlight;
    if (inFlight != null) {
      _backfillAgain = true;
      return inFlight;
    }
    final future = _runBackfill();
    _backfillInFlight = future;
    return future;
  }

  Future<void> _runBackfill() async {
    try {
      do {
        _backfillAgain = false;
        await syncAllPending();
      } while (_backfillAgain);
    } on Object catch (e) {
      // 有意降级：向量补齐是锦上添花，失败由下次数据变化/启动重试。
      diagnostics.record(e, source: 'embeddingIndex');
    } finally {
      _backfillInFlight = null;
    }
  }

  static Uint8List _toBytes(Float32List v) {
    final data = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      data.setFloat32(i * 4, v[i], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  /// blob → Float32List；长度不对（旧版本模型）返回 null。
  static Float32List? fromBytes(Uint8List? bytes) {
    if (bytes == null || bytes.length != BgeEmbedder.dimension * 4) return null;
    final data = ByteData.sublistView(bytes);
    final out = Float32List(BgeEmbedder.dimension);
    for (var i = 0; i < out.length; i++) {
      out[i] = data.getFloat32(i * 4, Endian.little);
    }
    return out;
  }
}

/// 一张卡 → 用来算向量的文本。
///
/// 只取「正面 + 背面 + 标签」，不取 id/状态那类元数据：
/// 召回要匹配的是用户问的内容，不是卡片的管理字段。
String cardTextForEmbedding({
  required String modelType,
  required String fieldsJson,
  required String tagsJson,
}) {
  String front = '';
  String back = '';
  try {
    final f = jsonDecode(fieldsJson) as Map<String, dynamic>;
    switch (modelType) {
      case 'basic':
        front = (f['front'] as String?) ?? '';
        back = (f['back'] as String?) ?? '';
      case 'cloze':
        front = (f['text'] as String?) ?? '';
      case 'choice':
        front = (f['question'] as String?) ?? '';
        final opts = (f['options'] as List?)?.cast<Object?>() ?? const [];
        back = opts.map((e) => e.toString()).join(' ');
      default:
        front = (f['front'] as String?) ?? '';
    }
  } catch (_) {
    // 有意降级：卡片字段 JSON 损坏时该卡不参与向量化（与其他坏字段一致）。
    return '';
  }
  final tags = <String>[];
  try {
    tags.addAll((jsonDecode(tagsJson) as List).cast<String>());
  } catch (_) {
    // 有意降级：标签 JSON 损坏时按无标签处理。
  }
  final parts = [
    front,
    back,
    if (tags.isNotEmpty) tags.join(' '),
  ].where((e) => e.trim().isNotEmpty);
  return parts.join(' ').trim();
}
