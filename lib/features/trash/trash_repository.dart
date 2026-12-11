import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';

enum TrashKind { deck, note }

class TrashItem {
  const TrashItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.deckName,
    required this.deletedAt,
    required this.cardCount,
  });

  final TrashKind kind;
  final int id;
  final String title;
  final String subtitle;
  final String deckName;
  final DateTime deletedAt;
  final int cardCount;

  String get key => '${kind.name}:$id';
}

/// §5.6 软删除与「彻底删除」的事务边界。
abstract interface class TrashRepository {
  Future<List<TrashItem>> listItems();

  Future<void> restoreNote(int noteId);

  Future<void> restoreDeck(int deckId);

  /// 物理删除单张卡片所属笔记（V1 basic 为 1 note : 1 card）。
  /// [deleteLogs] = false 时先把日志 card_id 置 NULL 归档（默认）。
  Future<void> purgeNote(int noteId, {required bool deleteLogs});

  Future<void> purgeDeck(int deckId, {required bool deleteLogs});
}

class DriftTrashRepository implements TrashRepository {
  DriftTrashRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<TrashItem>> listItems() async {
    final items = <TrashItem>[];
    final decks = await _db.customSelect(
      'SELECT id, name, deleted_at FROM decks WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC',
      readsFrom: {_db.decks},
    ).get();
    for (final row in decks) {
      final deckId = row.read<int>('id');
      final notes = await _db.customSelect(
        'SELECT COUNT(*) AS c FROM notes WHERE deck_id = ? AND deleted_at IS NOT NULL',
        variables: [Variable.withInt(deckId)],
        readsFrom: {_db.notes},
      ).getSingle();
      items.add(
        TrashItem(
          kind: TrashKind.deck,
          id: deckId,
          title: row.read<String>('name'),
          subtitle: '科目',
          deckName: row.read<String>('name'),
          deletedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('deleted_at'), isUtc: true),
          cardCount: notes.read<int?>('c') ?? 0,
        ),
      );
    }

    final notes = await _db.customSelect(
      '''
      SELECT n.id, n.deck_id, n.fields_json, n.deleted_at, d.name AS deck_name,
             (SELECT COUNT(*) FROM cards c WHERE c.note_id = n.id) AS card_count
        FROM notes n JOIN decks d ON d.id = n.deck_id
       WHERE n.deleted_at IS NOT NULL AND d.deleted_at IS NULL
       ORDER BY n.deleted_at DESC
      ''',
      readsFrom: {_db.notes, _db.decks},
    ).get();
    for (final row in notes) {
      final fields = jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
      items.add(
        TrashItem(
          kind: TrashKind.note,
          id: row.read<int>('id'),
          title: (fields['front'] as String?) ?? '',
          subtitle: (fields['back'] as String?) ?? '',
          deckName: row.read<String>('deck_name'),
          deletedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('deleted_at'), isUtc: true),
          cardCount: row.read<int?>('card_count') ?? 0,
        ),
      );
    }
    return items;
  }

  @override
  Future<void> restoreNote(int noteId) async {
    await _db.transaction(() async {
      await _db.customStatement('UPDATE notes SET deleted_at = NULL, updated_at = ? WHERE id = ?', [
        DateTime.now().toUtc().millisecondsSinceEpoch,
        noteId,
      ]);
      try {
        await _db.customStatement('UPDATE cards SET deleted_at = NULL WHERE note_id = ?', [noteId]);
      } catch (e) {
        // 部分唯一索引冲突：该 (note_id, ord) 已有活跃卡
        await _db.customStatement('UPDATE notes SET deleted_at = ? WHERE id = ?', [
          DateTime.now().toUtc().millisecondsSinceEpoch,
          noteId,
        ]);
        throw StateError('恢复失败：该卡片位置已有活跃卡（$e）');
      }
    });
  }

  @override
  Future<void> restoreDeck(int deckId) async {
    await _db.transaction(() async {
      await _db.customStatement('UPDATE decks SET deleted_at = NULL WHERE id = ?', [deckId]);
      await _db.customStatement('UPDATE notes SET deleted_at = NULL WHERE deck_id = ? AND deleted_at IS NOT NULL', [deckId]);
      try {
        await _db.customStatement('UPDATE cards SET deleted_at = NULL WHERE deck_id = ? AND deleted_at IS NOT NULL', [deckId]);
      } catch (e) {
        await _db.customStatement('UPDATE decks SET deleted_at = ? WHERE id = ?', [
          DateTime.now().toUtc().millisecondsSinceEpoch,
          deckId,
        ]);
        throw StateError('恢复科目失败：存在卡片位置冲突（$e）');
      }
    });
  }

  @override
  Future<void> purgeNote(int noteId, {required bool deleteLogs}) async {
    await _db.transaction(() async {
      final cardRows = await _db.customSelect(
        'SELECT id FROM cards WHERE note_id = ?',
        variables: [Variable.withInt(noteId)],
        readsFrom: {_db.cards},
      ).get();
      for (final row in cardRows) {
        await _purgeCardRow(row.read<int>('id'), deleteLogs: deleteLogs);
      }
      await _db.customStatement('DELETE FROM notes WHERE id = ?', [noteId]);
    });
  }

  @override
  Future<void> purgeDeck(int deckId, {required bool deleteLogs}) async {
    await _db.transaction(() async {
      final cardRows = await _db.customSelect(
        'SELECT id FROM cards WHERE deck_id = ?',
        variables: [Variable.withInt(deckId)],
        readsFrom: {_db.cards},
      ).get();
      for (final row in cardRows) {
        await _purgeCardRow(row.read<int>('id'), deleteLogs: deleteLogs);
      }
      await _db.customStatement('DELETE FROM notes WHERE deck_id = ?', [deckId]);
      await _db.customStatement('DELETE FROM review_sessions WHERE deck_id = ?', [deckId]);
      await _db.customStatement('DELETE FROM daily_counters WHERE deck_id = ?', [deckId]);
      await _db.customStatement('DELETE FROM decks WHERE id = ?', [deckId]);
    });
  }

  Future<void> _purgeCardRow(int cardId, {required bool deleteLogs}) async {
    if (deleteLogs) {
      await _db.customStatement('DELETE FROM review_logs WHERE card_id = ?', [cardId]);
    } else {
      await _db.customStatement('UPDATE review_logs SET card_id = NULL WHERE card_id = ?', [cardId]);
    }
    await _db.customStatement('DELETE FROM cards WHERE id = ?', [cardId]);
  }
}
