import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import 'dedupe.dart';
import 'models.dart';

class DriftCardRepository implements CardRepository {
  DriftCardRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<CardItem>> listCards({
    required int deckId,
    String query = '',
    List<String> tags = const [],
  }) async {
    final like = '%${query.trim()}%';
    final variables = <Variable<Object>>[
      Variable.withInt(deckId),
      Variable.withString(like),
      Variable.withString(like),
    ];
    var tagFilter = '';
    if (tags.isNotEmpty) {
      final placeholders = List.filled(tags.length, '?').join(', ');
      variables
        ..addAll(tags.map(Variable.withString))
        ..add(Variable.withInt(tags.length));
      // 与语义：命中数等于选中的标签数
      tagFilter =
          'AND (SELECT COUNT(DISTINCT je.value) FROM json_each(n.tags_json) je '
          'WHERE je.value IN ($placeholders)) = ?';
    }
    final rows = await _db.customSelect(
      '''
      SELECT c.*, n.model_type AS model_type, n.fields_json AS fields_json,
             n.tags_json AS tags_json
        FROM cards c
        JOIN notes n ON n.id = c.note_id
       WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL AND c.deck_id = ?
         AND (? = '%%' OR n.fields_json LIKE ?)
         $tagFilter
       ORDER BY c.due ASC
      ''',
      variables: variables,
      readsFrom: {_db.cards, _db.notes},
    ).get();
    return rows.map(_mapCard).toList();
  }

  @override
  Future<List<String>> availableTags(int deckId) async {
    final rows = await _db.customSelect(
      '''
      SELECT DISTINCT je.value AS tag
        FROM notes n, json_each(n.tags_json) je
       WHERE n.deck_id = ? AND n.deleted_at IS NULL
       ORDER BY tag ASC
      ''',
      variables: [Variable.withInt(deckId)],
      readsFrom: {_db.notes},
    ).get();
    return [for (final row in rows) row.read<String>('tag')];
  }

  @override
  Future<CardItem?> findCard(int cardId) async {
    final rows = await _db.customSelect(
      '''
      SELECT c.*, n.model_type AS model_type, n.fields_json AS fields_json,
             n.tags_json AS tags_json
        FROM cards c
        JOIN notes n ON n.id = c.note_id
       WHERE c.id = ? AND c.deleted_at IS NULL AND n.deleted_at IS NULL
      ''',
      variables: [Variable.withInt(cardId)],
      readsFrom: {_db.cards, _db.notes},
    ).get();
    if (rows.isEmpty) return null;
    return _mapCard(rows.first);
  }

  @override
  Future<int> createBasicCard({
    required int deckId,
    required String front,
    required String back,
    List<String> tags = const [],
    String source = 'manual',
  }) async {
    final now = DateTime.now().toUtc();
    final ms = now.millisecondsSinceEpoch;
    return _db.transaction(() async {
      final noteId = await _db.into(_db.notes).insert(
        NotesCompanion.insert(
          deckId: deckId,
          modelType: NoteModelType.basic.wire,
          fieldsJson: jsonEncode({'front': front, 'back': back}),
          tagsJson: Value(jsonEncode(tags)),
          source: source,
          createdAt: ms,
          updatedAt: ms,
        ),
      );
      return _db.into(_db.cards).insert(
        CardsCompanion.insert(
          noteId: noteId,
          deckId: deckId,
          ord: 0,
          state: CardState.newCard.value,
          due: ms,
          fsrsVersion: const Value(null),
        ),
      );
    });
  }

  @override
  Future<void> updateBasicCard({
    required int cardId,
    required String front,
    required String back,
    List<String> tags = const [],
  }) async {
    final card = await findCard(cardId);
    if (card == null) return;
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.notes)..where((t) => t.id.equals(card.noteId))).write(
        NotesCompanion(
          fieldsJson: Value(jsonEncode({'front': front, 'back': back})),
          tagsJson: Value(jsonEncode(tags)),
          updatedAt: Value(ms),
        ),
      );
    });
  }

  @override
  Future<void> softDeleteCard(int cardId) async {
    final card = await findCard(cardId);
    if (card == null) return;
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.cards)..where((t) => t.noteId.equals(card.noteId))).write(
        CardsCompanion(deletedAt: Value(ms)),
      );
      await (_db.update(_db.notes)..where((t) => t.id.equals(card.noteId))).write(
        NotesCompanion(deletedAt: Value(ms)),
      );
    });
  }

  @override
  Future<CardStats> stats({required int deckId, required DateTime now}) async {
    final rows = await _db.customSelect(
      '''
      SELECT
        COUNT(*) AS total,
        SUM(CASE WHEN due <= ? THEN 1 ELSE 0 END) AS due,
        SUM(CASE WHEN state = 0 THEN 1 ELSE 0 END) AS new_cards,
        SUM(CASE WHEN state IN (1,3) THEN 1 ELSE 0 END) AS learning
       FROM cards
      WHERE deck_id = ? AND deleted_at IS NULL AND suspended = 0
      ''',
      variables: [
        Variable.withInt(now.millisecondsSinceEpoch),
        Variable.withInt(deckId),
      ],
      readsFrom: {_db.cards},
    ).get();
    final row = rows.first;
    return CardStats(
      total: row.read<int?>('total') ?? 0,
      due: row.read<int?>('due') ?? 0,
      newCards: row.read<int?>('new_cards') ?? 0,
      learning: row.read<int?>('learning') ?? 0,
    );
  }

  CardItem _mapCard(QueryRow row) {
    final fields = jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
    final tags = (jsonDecode(row.read<String>('tags_json')) as List).cast<String>();
    final last = row.read<int?>('last_review');
    return CardItem(
      id: row.read<int>('id'),
      noteId: row.read<int>('note_id'),
      deckId: row.read<int>('deck_id'),
      ord: row.read<int>('ord'),
      modelType: NoteModelType.fromWire(row.read<String>('model_type')),
      front: (fields['front'] as String?) ?? '',
      back: (fields['back'] as String?) ?? '',
      tags: tags,
      state: CardState.fromValue(row.read<int>('state')),
      stepIdx: row.read<int>('step_idx'),
      stability: row.read<double>('stability'),
      difficulty: row.read<double>('difficulty'),
      due: DateTime.fromMillisecondsSinceEpoch(row.read<int>('due'), isUtc: true),
      lastReview: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last, isUtc: true),
      reps: row.read<int>('reps'),
      lapses: row.read<int>('lapses'),
    );
  }

  /// 供导入去重使用：返回当前 Deck 已存在的去重键集合。
  Future<Set<String>> existingDedupeKeys(int deckId) async {
    final rows = await _db.customSelect(
      '''
      SELECT n.fields_json AS fields_json
        FROM notes n
       WHERE n.deck_id = ? AND n.deleted_at IS NULL
      ''',
      variables: [Variable.withInt(deckId)],
      readsFrom: {_db.notes},
    ).get();
    final keys = <String>{};
    for (final row in rows) {
      final fields = jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
      keys.add(dedupeKey(
        front: (fields['front'] as String?) ?? '',
        back: (fields['back'] as String?) ?? '',
      ));
    }
    return keys;
  }
}
