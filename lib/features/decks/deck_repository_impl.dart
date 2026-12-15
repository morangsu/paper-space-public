import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import 'deck_tree.dart';
import 'models.dart';

class DriftDeckRepository implements DeckRepository {
  DriftDeckRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<Deck>> listDecks() async {
    final query = _db.select(_db.decks)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]);
    final rows = await query.get();
    return [
      for (final row in rows)
        () {
          final parsed = DeckConfig.parse(row.configJson);
          return Deck(
            id: row.id,
            name: row.name,
            config: parsed.config,
            createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
            parentId: row.parentId,
            configProblems: parsed.problems,
          );
        }(),
    ];
  }

  @override
  Future<Deck> createDeck(
    String name, {
    DeckConfig config = DeckConfig.defaults,
    int? parentId,
  }) async {
    if (parentId != null) await _requireRootParent(parentId);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = await _db.into(_db.decks).insert(
      DecksCompanion.insert(
        name: name,
        createdAt: now,
        configJson: Value(jsonEncode(config.toJson())),
        parentId: Value(parentId),
      ),
    );
    return Deck(
      id: id,
      name: name,
      config: config,
      createdAt: DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
      parentId: parentId,
    );
  }

  @override
  Future<void> renameDeck(int deckId, String name) async {
    await (_db.update(_db.decks)..where((t) => t.id.equals(deckId))).write(
      DecksCompanion(name: Value(name)),
    );
  }

  @override
  Future<void> updateConfig(int deckId, DeckConfig config) async {
    await (_db.update(_db.decks)..where((t) => t.id.equals(deckId))).write(
      DecksCompanion(configJson: Value(jsonEncode(config.toJson()))),
    );
  }

  @override
  Future<bool> moveDeck(int deckId, int? newParentId) async {
    final all = await listDecks();
    final tree = DeckTree.of(all);
    if (tree.byId(deckId) == null) return false;
    if (newParentId != null && newParentId == deckId) return false;
    // 有子科目的科目不能被挂到别人下面：它的子科目会变成第三层。
    // 契约限 2 层，这里宁可拒绝也不悄悄把子科目挪走。
    if (newParentId != null && tree.childCount(deckId) > 0) {
      throw StateError('「${tree.byId(deckId)!.name}」下还有子科目，不能再移动到别的科目里');
    }
    if (newParentId != null) await _requireRootParent(newParentId);
    final current = tree.byId(deckId)!.parentId;
    if (current == newParentId) return false;
    await (_db.update(_db.decks)..where((t) => t.id.equals(deckId))).write(
      DecksCompanion(parentId: Value(newParentId)),
    );
    return true;
  }

  @override
  Future<int> archiveDeck(int deckId) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final children = await (_db.select(_db.decks)..where(
          (t) => t.parentId.equals(deckId) & t.deletedAt.isNull(),
        ))
        .get();
    return _db.transaction(() async {
      for (final child in children) {
        await (_db.update(_db.decks)..where((t) => t.id.equals(child.id))).write(
          DecksCompanion(deletedAt: Value(now)),
        );
      }
      await (_db.update(_db.decks)..where((t) => t.id.equals(deckId))).write(
        DecksCompanion(deletedAt: Value(now)),
      );
      return children.length;
    });
  }

  @override
  Future<Map<int, int>> dueCountsByDeck({
    required DateTime now,
    List<int>? scopeIds,
  }) async {
    // scopeIds 为 null = 全部科目；空表 = 这个范围没科目，直接返回空
    // （不能省掉 WHERE，否则 IN (NULL) 的语义会被查成全表）。
    if (scopeIds != null && scopeIds.isEmpty) return const {};
    final scope = scopeIds == null
        ? ''
        : ' AND deck_id IN ${deckScopePlaceholders(scopeIds)}';
    final rows = await _db
        .customSelect(
          '''
      SELECT deck_id AS deck_id, COUNT(*) AS c
        FROM cards
       WHERE deleted_at IS NULL AND suspended = 0 AND due <= ?$scope
       GROUP BY deck_id
      ''',
          variables: [
            Variable.withInt(now.millisecondsSinceEpoch),
            for (final id in scopeIds ?? const <int>[]) Variable.withInt(id),
          ],
          readsFrom: {_db.cards},
        )
        .get();
    return {
      for (final row in rows) row.read<int>('deck_id'): row.read<int>('c'),
    };
  }

  @override
  Future<Map<int, int>> cardCountsByDeck() async {
    // 这里数**全部未删除的卡**（含 suspended），它不是「待复习」口径：
    // 科目页画的是「这一科有多少张卡」，把挂起的排掉会让数字和卡库对不上。
    final rows = await _db
        .customSelect(
          'SELECT deck_id AS deck_id, COUNT(*) AS c FROM cards '
          'WHERE deleted_at IS NULL GROUP BY deck_id',
          readsFrom: {_db.cards},
        )
        .get();
    return {
      for (final row in rows) row.read<int>('deck_id'): row.read<int>('c'),
    };
  }

  /// 父必须存在、未删除，且自己是根——否则就出现第三层。
  Future<void> _requireRootParent(int parentId) async {
    final rows = await (_db.select(
      _db.decks,
    )..where((t) => t.id.equals(parentId) & t.deletedAt.isNull())).get();
    if (rows.isEmpty) throw StateError('父科目不存在或已删除');
    final parent = rows.first;
    if (parent.parentId != null) {
      throw StateError('「${parent.name}」已经是子科目，科目最多两层');
    }
  }
}
