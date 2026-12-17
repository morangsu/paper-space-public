import 'package:drift/drift.dart';

import '../../core/db/database.dart';

/// 标签使用量（§5.9：标签随科目隔离；本轮按当前科目管理）。
class TagUsage {
  const TagUsage({required this.tag, required this.noteCount, required this.cardCount});

  final String tag;
  final int noteCount;
  final int cardCount;
}

abstract interface class TagRepository {
  /// 当前科目的标签，按使用量降序。
  Future<List<TagUsage>> list(int deckId);

  /// 重命名（改成本科目已有的名字即合并并去重）；返回受影响笔记数。
  Future<int> rename({required int deckId, required String from, required String to});

  /// 从本科目所有笔记里移除该标签（不删卡）；返回受影响笔记数。
  Future<int> remove({required int deckId, required String tag});

  /// 给单篇笔记加一个标签（卡库滑动「加标签」用）；已存在则不重复添加。
  Future<void> addTagToNote({required int noteId, required String tag});
}

class DriftTagRepository implements TagRepository {
  DriftTagRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<TagUsage>> list(int deckId) async {
    final rows = await _db.customSelect(
      'SELECT je.value AS tag, COUNT(DISTINCT n.id) AS notes, COUNT(c.id) AS cards '
      'FROM notes n JOIN json_each(n.tags_json) je '
      'LEFT JOIN cards c ON c.note_id = n.id AND c.deleted_at IS NULL '
      'WHERE n.deck_id = ? AND n.deleted_at IS NULL '
      'GROUP BY je.value ORDER BY notes DESC, cards DESC, tag ASC',
      variables: [Variable.withInt(deckId)],
      readsFrom: {_db.notes, _db.cards},
    ).get();
    return [
      for (final row in rows)
        TagUsage(
          tag: row.read<String>('tag'),
          noteCount: row.read<int>('notes'),
          cardCount: row.read<int>('cards'),
        ),
    ];
  }

  @override
  Future<int> rename({required int deckId, required String from, required String to}) async {
    final target = to.trim();
    if (target.isEmpty) throw const TagEditError('标签名不能为空');
    if (target == from) return 0;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    // 单事务：把所有 from 换成 to，再用 DISTINCT 去重（from 与 to 同时存在时即合并）。
    return _db.transaction(() async {
      final affected = await _db
          .customSelect(
            'SELECT id FROM notes WHERE deck_id = ? AND deleted_at IS NULL '
            'AND EXISTS (SELECT 1 FROM json_each(notes.tags_json) WHERE value = ?)',
            variables: [
              Variable.withInt(deckId),
              Variable.withString(from),
            ],
          )
          .get();
      final count = await _db.customUpdate(
        'UPDATE notes SET tags_json = ('
        '  SELECT json_group_array(DISTINCT v) FROM ('
        '    SELECT CASE WHEN je.value = ? THEN ? ELSE je.value END AS v '
        '    FROM json_each(notes.tags_json) je)), updated_at = ? '
        'WHERE deck_id = ? AND deleted_at IS NULL '
        'AND EXISTS (SELECT 1 FROM json_each(notes.tags_json) WHERE value = ?)',
        variables: [
          Variable.withString(from),
          Variable.withString(target),
          Variable.withInt(now),
          Variable.withInt(deckId),
          Variable.withString(from),
        ],
        updates: {_db.notes},
      );
      // 标签进了向量文本（cardTextForEmbedding 拼 tags），改名后旧向量作废。
      await _markNotesEmbeddingDirty(affected.map((r) => r.read<int>('id')));
      return count;
    });
  }

  @override
  Future<int> remove({required int deckId, required String tag}) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    return _db.transaction(() async {
      final affected = await _db
          .customSelect(
            'SELECT id FROM notes WHERE deck_id = ? AND deleted_at IS NULL '
            'AND EXISTS (SELECT 1 FROM json_each(notes.tags_json) WHERE value = ?)',
            variables: [
              Variable.withInt(deckId),
              Variable.withString(tag),
            ],
          )
          .get();
      final count = await _db.customUpdate(
        'UPDATE notes SET tags_json = ('
        '  SELECT json_group_array(je.value) FROM json_each(notes.tags_json) je '
        '  WHERE je.value <> ?), updated_at = ? '
        'WHERE deck_id = ? AND deleted_at IS NULL '
        'AND EXISTS (SELECT 1 FROM json_each(notes.tags_json) WHERE value = ?)',
        variables: [
          Variable.withString(tag),
          Variable.withInt(now),
          Variable.withInt(deckId),
          Variable.withString(tag),
        ],
        updates: {_db.notes},
      );
      await _markNotesEmbeddingDirty(affected.map((r) => r.read<int>('id')));
      return count;
    });
  }

  @override
  Future<void> addTagToNote({required int noteId, required String tag}) async {
    final target = tag.trim();
    if (target.isEmpty) throw const TagEditError('标签名不能为空');
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    // json_group_array(DISTINCT ...) 保证重复标签不会写两遍。
    await _db.customUpdate(
      'UPDATE notes SET tags_json = ('
      '  SELECT json_group_array(DISTINCT v) FROM ('
      '    SELECT je.value AS v FROM json_each(notes.tags_json) je '
      '    UNION SELECT ?)), updated_at = ? '
      'WHERE id = ? AND deleted_at IS NULL',
      variables: [
        Variable.withString(target),
        Variable.withInt(now),
        Variable.withInt(noteId),
      ],
      updates: {_db.notes},
    );
    await _markNotesEmbeddingDirty([noteId]);
  }

  /// 这些笔记的正文/标签变了：卡片向量作废，等补齐任务重算。
  /// 只清版本、保留字节（与 CardRepository 的标记口径一致）。
  Future<void> _markNotesEmbeddingDirty(Iterable<int> noteIds) async {
    final ids = noteIds.toList();
    if (ids.isEmpty) return;
    final placeholders = List.filled(ids.length, '?').join(',');
    await _db.customStatement(
      'UPDATE cards SET embedding_model_version = NULL '
      'WHERE note_id IN ($placeholders)',
      ids,
    );
  }
}

class TagEditError implements Exception {
  const TagEditError(this.message);

  final String message;

  @override
  String toString() => message;
}
