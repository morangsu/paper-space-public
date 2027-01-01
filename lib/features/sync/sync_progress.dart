import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../review/review_repository_impl.dart';
import '../settings/backup_models.dart';
import 'sync_models.dart';

/// 仅复习进度同步包（不含笔记正文、图片、向量和 AI 数据）。
///
/// 和完整备份包刻意分开：旧版合并服务只认 `paper_space.backup`，
/// 遇到本包会明确拒绝，而不是把缺少正文的进度包当成内容包吃下。
Future<Map<String, dynamic>> buildProgressPackage(
  AppDatabase db, {
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final decks = await _select(
    db,
    'SELECT id, name, parent_id, deleted_at FROM decks WHERE deleted_at IS NULL',
  );
  final notes = await _select(
    db,
    'SELECT id, uid, deck_id, deleted_at FROM notes WHERE deleted_at IS NULL',
  );
  final cards = await _select(
    db,
    'SELECT id, note_id, deck_id, ord, state, step_idx, stability, difficulty, '
    'fsrs_version, due, last_review, reps, lapses, suspended, buried_until, '
    'leech, starred FROM cards WHERE deleted_at IS NULL',
  );
  final logs = await _select(
    db,
    'SELECT card_id, grade, reviewed_at, reviewed_local_date, fsrs_version, '
    'state_before, state_after, elapsed_ms, elapsed_days, scheduled_days, '
    'interval_before_ms, stability_after, difficulty_after FROM review_logs '
    // 孤儿日志（卡片已删除/进回收站，card_id 为 NULL）没有可匹配的卡片，
    // 不带进进度包，否则对端每次合并都只会报「跳过 N 条对端日志」。
    'WHERE card_id IS NOT NULL',
  );
  final counters = await _select(
    db,
    'SELECT date_local, deck_id, new_count, review_count FROM daily_counters',
  );
  return <String, dynamic>{
    'format': progressFormat,
    'format_version': progressFormatVersion,
    'schema_version': backupSchemaVersion,
    'exported_at': at.toUtc().toIso8601String(),
    'decks': decks,
    'notes': notes,
    'cards': cards,
    'review_logs': logs,
    'daily_counters': counters,
  };
}

/// 仅进度合并的结果；由 SyncMergeService 转成页面用的 SyncMergeReport。
class ProgressMergeResult {
  const ProgressMergeResult({
    this.cardsUpdated = 0,
    this.logsAdded = 0,
    this.countersMerged = 0,
    this.cardsMissing = 0,
    this.logsSkipped = 0,
    this.warnings = const [],
  });

  final int cardsUpdated;
  final int logsAdded;
  final int countersMerged;
  final int cardsMissing;
  final int logsSkipped;
  final List<String> warnings;
}

/// 仅进度合并：只更新本机已有笔记/卡片的复习状态，绝不创建笔记或卡片，
/// 也不改笔记正文、删除状态和向量。找不到对应卡片的进度跳过并计数。
Future<ProgressMergeResult> mergeProgressOnly(
  AppDatabase db,
  Map<String, dynamic> package, {
  DateTime? now,
  bool preserveActiveSessions = false,
}) async {
  final version = package['format_version'];
  if (version is! int || version > progressFormatVersion) {
    throw FormatException('同步进度包来自更新的版本，请先升级本机 App');
  }
  final schema = package['schema_version'];
  if (schema is! int || schema > backupSchemaVersion) {
    throw FormatException('同步进度包 schema 高于本机，拒绝合并');
  }
  final at = now ?? DateTime.now();
  if (preserveActiveSessions) {
    late ProgressMergeResult result;
    await db.transaction(() async {
      final active = await (db.select(db.reviewSessions)
            ..where((t) => t.status.equals(0))
            ..limit(1))
          .get();
      if (active.isNotEmpty) throw const SyncActiveSessionException();
      result = await _mergeProgress(db, package, now: at);
    });
    return result;
  }
  // 合并会覆盖卡片并清掉计数器里的预留，先归还本机进行中的会话，避免状态打架。
  await DriftReviewRepository(db).closeAllActiveSessions(now: at, forceAll: true);
  late ProgressMergeResult result;
  await db.transaction(() async {
    result = await _mergeProgress(db, package, now: at);
  });
  return result;
}

Future<ProgressMergeResult> _mergeProgress(
  AppDatabase db,
  Map<String, dynamic> package, {
  required DateTime now,
}) async {
  final warnings = <String>[];
  final decks = _rows(package, 'decks');
  final notes = _rows(package, 'notes');
  final cards = _rows(package, 'cards');
  final logs = _rows(package, 'review_logs');
  final counters = _rows(package, 'daily_counters');

  final localDecks = await db.select(db.decks).get();
  final deckIdByName = <String, int>{
    for (final deck in localDecks)
      if (deck.deletedAt == null) deck.name: deck.id,
  };
  final deckMap = <int, int>{};
  for (final row in decks) {
    final oldId = _int(row, 'id');
    final name = _str(row, 'name');
    if (oldId == null || name == null) continue;
    final localId = deckIdByName[name];
    if (localId != null) deckMap[oldId] = localId;
  }

  final localNotes = await db.select(db.notes).get();
  final byUid = <String, NoteRow>{
    for (final note in localNotes)
      if (note.uid != null && note.deletedAt == null) note.uid!: note,
  };
  final noteMap = <int, int>{};
  for (final row in notes) {
    final oldId = _int(row, 'id');
    final uid = _str(row, 'uid');
    if (oldId == null || uid == null || _int(row, 'deleted_at') != null) {
      continue;
    }
    final local = byUid[uid];
    if (local != null) noteMap[oldId] = local.id;
  }

  final localCards = await db.select(db.cards).get();
  final cardByKey = <(int, int), CardRow>{
    for (final card in localCards)
      if (card.deletedAt == null) (card.noteId, card.ord): card,
  };
  final cardMap = <int, int>{};
  var cardsUpdated = 0;
  var cardsMissing = 0;
  for (final row in cards) {
    final oldId = _int(row, 'id');
    final oldNoteId = _int(row, 'note_id');
    if (oldId == null || oldNoteId == null) continue;
    final localNoteId = noteMap[oldNoteId];
    if (localNoteId == null) {
      cardsMissing++;
      continue;
    }
    final ord = _int(row, 'ord') ?? 0;
    final local = cardByKey[(localNoteId, ord)];
    if (local == null) {
      cardsMissing++;
      continue;
    }
    cardMap[oldId] = local.id;
    final remoteReps = _int(row, 'reps') ?? 0;
    final remoteLast = _int(row, 'last_review') ?? 0;
    final localLast = local.lastReview ?? 0;
    final remoteWins =
        remoteReps > local.reps ||
        (remoteReps == local.reps && remoteLast > localLast);
    if (!remoteWins) continue;
    // 只覆盖复习进度列：正文、科目归属、删除状态和向量一律不碰。
    await db.customStatement(
      'UPDATE cards SET state = ?, due = ?, step_idx = ?, stability = ?, difficulty = ?, '
      'fsrs_version = ?, last_review = ?, reps = ?, lapses = ?, suspended = ?, '
      'buried_until = ?, leech = ?, starred = ? WHERE id = ?',
      [
        _int(row, 'state') ?? local.state,
        _int(row, 'due') ?? local.due,
        _int(row, 'step_idx') ?? local.stepIdx,
        _double(row, 'stability') ?? local.stability,
        _double(row, 'difficulty') ?? local.difficulty,
        _str(row, 'fsrs_version') ?? local.fsrsVersion,
        _int(row, 'last_review') ?? local.lastReview,
        remoteReps,
        _int(row, 'lapses') ?? local.lapses,
        _int(row, 'suspended') ?? local.suspended,
        _int(row, 'buried_until') ?? local.buriedUntil,
        _int(row, 'leech') ?? local.leech,
        _int(row, 'starred') ?? local.starred,
        local.id,
      ],
    );
    cardsUpdated++;
  }
  if (cardsMissing > 0) {
    warnings.add('跳过 $cardsMissing 张本机没有对应笔记/卡片的进度');
  }

  var logsAdded = 0;
  var logsSkipped = 0;
  if (logs.isNotEmpty) {
    final existing = await db
        .customSelect('SELECT card_id, reviewed_at, grade FROM review_logs')
        .get();
    final seen = <String>{
      for (final row in existing)
        '${row.read<int?>('card_id') ?? -1}|${row.read<int>('reviewed_at')}|${row.read<int>('grade')}',
    };
    for (final row in logs) {
      final oldCardId = _int(row, 'card_id');
      // 旧版对端包可能还带着 card_id 为 NULL 的孤儿日志：它本来就没有卡片可对，
      // 静默忽略即可，不要计进「对端卡片不在本机」的跳过数制造噪音。
      if (oldCardId == null) continue;
      final mapped = cardMap[oldCardId];
      if (mapped == null) {
        logsSkipped++;
        continue;
      }
      final reviewedAt = _int(row, 'reviewed_at') ?? now.millisecondsSinceEpoch;
      final grade = _int(row, 'grade') ?? 3;
      if (!seen.add('$mapped|$reviewedAt|$grade')) continue;
      await db.into(db.reviewLogs).insert(
        ReviewLogsCompanion.insert(
          cardId: Value(mapped),
          grade: grade,
          reviewedAt: reviewedAt,
          reviewedLocalDate: _str(row, 'reviewed_local_date') ?? '',
          fsrsVersion: _str(row, 'fsrs_version') ?? '6',
          stateBefore: _int(row, 'state_before') ?? 0,
          stateAfter: _int(row, 'state_after') ?? 0,
          elapsedMs: _int(row, 'elapsed_ms') ?? 0,
          elapsedDays: _double(row, 'elapsed_days') ?? 0,
          scheduledDays: Value(_double(row, 'scheduled_days')),
          intervalBeforeMs: Value(_int(row, 'interval_before_ms')),
          stabilityAfter: _double(row, 'stability_after') ?? 0,
          difficultyAfter: _double(row, 'difficulty_after') ?? 0,
        ),
      );
      logsAdded++;
    }
  }
  if (logsSkipped > 0) {
    warnings.add('跳过 $logsSkipped 条对端卡片不在本机的日志');
  }

  var countersMerged = 0;
  for (final row in counters) {
    final date = _str(row, 'date_local');
    final oldDeckId = _int(row, 'deck_id');
    if (date == null || oldDeckId == null) continue;
    final deckId = deckMap[oldDeckId];
    if (deckId == null) continue;
    final localRows = await db
        .customSelect(
          'SELECT new_count, review_count FROM daily_counters WHERE date_local = ? AND deck_id = ?',
          variables: [Variable.withString(date), Variable.withInt(deckId)],
          readsFrom: {db.dailyCounters},
        )
        .get();
    final remoteNew = _int(row, 'new_count') ?? 0;
    final remoteReview = _int(row, 'review_count') ?? 0;
    var newCount = remoteNew;
    var reviewCount = remoteReview;
    if (localRows.isNotEmpty) {
      final local = localRows.first;
      final localNew = local.read<int>('new_count');
      final localReview = local.read<int>('review_count');
      newCount = localNew > remoteNew ? localNew : remoteNew;
      reviewCount = localReview > remoteReview ? localReview : remoteReview;
    }
    await db.customStatement(
      '''
      INSERT INTO daily_counters (date_local, deck_id, new_count, review_count, reserved_review, reserved_new)
      VALUES (?, ?, ?, ?, 0, 0)
      ON CONFLICT(date_local, deck_id) DO UPDATE SET
        new_count = excluded.new_count,
        review_count = excluded.review_count,
        reserved_review = 0,
        reserved_new = 0
      ''',
      [date, deckId, newCount, reviewCount],
    );
    countersMerged++;
  }

  return ProgressMergeResult(
    cardsUpdated: cardsUpdated,
    logsAdded: logsAdded,
    countersMerged: countersMerged,
    cardsMissing: cardsMissing,
    logsSkipped: logsSkipped,
    warnings: warnings,
  );
}

Future<List<Map<String, dynamic>>> _select(
  AppDatabase db,
  String sql,
) async {
  final rows = await db.customSelect(sql).get();
  return [for (final row in rows) Map<String, dynamic>.from(row.data)];
}

List<Map<String, dynamic>> _rows(Map<String, dynamic> json, String table) {
  final raw = json[table];
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map<String, dynamic>) row,
  ];
}

int? _int(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

double? _double(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is num) return value.toDouble();
  return null;
}

String? _str(Map<String, dynamic> row, String key) {
  final value = row[key];
  return value is String ? value : null;
}
