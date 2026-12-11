import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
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
            configProblems: parsed.problems,
          );
        }(),
    ];
  }

  @override
  Future<Deck> createDeck(String name, {DeckConfig config = DeckConfig.defaults}) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = await _db.into(_db.decks).insert(
      DecksCompanion.insert(
        name: name,
        createdAt: now,
        configJson: Value(jsonEncode(config.toJson())),
      ),
    );
    return Deck(
      id: id,
      name: name,
      config: config,
      createdAt: DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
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
  Future<void> archiveDeck(int deckId) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await (_db.update(_db.decks)..where((t) => t.id.equals(deckId))).write(
      DecksCompanion(deletedAt: Value(now)),
    );
  }

  @override
  Future<Map<int, int>> dueCountsByDeck({required DateTime now}) async {
    final rows = await _db.customSelect(
      '''
      SELECT deck_id AS deck_id, COUNT(*) AS c
        FROM cards
       WHERE deleted_at IS NULL AND suspended = 0 AND due <= ?
       GROUP BY deck_id
      ''',
      variables: [Variable.withInt(now.millisecondsSinceEpoch)],
      readsFrom: {_db.cards},
    ).get();
    return {
      for (final row in rows) row.read<int>('deck_id'): row.read<int>('c'),
    };
  }
}
