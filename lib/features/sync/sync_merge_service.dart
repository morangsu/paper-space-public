import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';
import '../cards/dedupe.dart';
import '../review/review_repository_impl.dart';
import '../settings/backup_models.dart';
import 'sync_models.dart';
import 'sync_progress.dart';

/// 双向合并的结果，页面按这个逐行展示「同步了什么」。
class SyncMergeReport {
  const SyncMergeReport({
    this.decksAdded = 0,
    this.notesAdded = 0,
    this.notesUpdated = 0,
    this.notesRemoved = 0,
    this.notesKept = 0,
    this.cardsAdded = 0,
    this.cardsUpdated = 0,
    this.cardsRemoved = 0,
    this.logsAdded = 0,
    this.countersMerged = 0,
    this.cardsMissing = 0,
    this.logsSkipped = 0,
    this.warnings = const [],
  });

  final int decksAdded;
  final int notesAdded;
  final int notesUpdated;
  final int notesRemoved;
  final int notesKept;
  final int cardsAdded;
  final int cardsUpdated;
  final int cardsRemoved;
  final int logsAdded;
  final int countersMerged;
  /// 仅进度同步：对端有进度、本机没有对应卡片的数量（跳过，不建空卡）。
  final int cardsMissing;
  /// 仅进度同步：日志的对端卡片在本机找不到或被跳过，未写入。
  final int logsSkipped;
  final List<String> warnings;

  bool get changedAnything =>
      decksAdded + notesAdded + notesUpdated + notesRemoved + cardsAdded + cardsUpdated + cardsRemoved + logsAdded > 0;

  /// 多对端逐份合并后汇总：计数相加，警告按「设备名」并入调用方。
  static SyncMergeReport combine(Iterable<SyncMergeReport> reports) {
    var decksAdded = 0, notesAdded = 0, notesUpdated = 0, notesRemoved = 0;
    var notesKept = 0, cardsAdded = 0, cardsUpdated = 0, cardsRemoved = 0;
    var logsAdded = 0, countersMerged = 0, cardsMissing = 0, logsSkipped = 0;
    final warnings = <String>[];
    for (final r in reports) {
      decksAdded += r.decksAdded;
      notesAdded += r.notesAdded;
      notesUpdated += r.notesUpdated;
      notesRemoved += r.notesRemoved;
      notesKept += r.notesKept;
      cardsAdded += r.cardsAdded;
      cardsUpdated += r.cardsUpdated;
      cardsRemoved += r.cardsRemoved;
      logsAdded += r.logsAdded;
      countersMerged += r.countersMerged;
      cardsMissing += r.cardsMissing;
      logsSkipped += r.logsSkipped;
      for (final warning in r.warnings) {
        if (!warnings.contains(warning)) warnings.add(warning);
      }
    }
    return SyncMergeReport(
      decksAdded: decksAdded,
      notesAdded: notesAdded,
      notesUpdated: notesUpdated,
      notesRemoved: notesRemoved,
      notesKept: notesKept,
      cardsAdded: cardsAdded,
      cardsUpdated: cardsUpdated,
      cardsRemoved: cardsRemoved,
      logsAdded: logsAdded,
      countersMerged: countersMerged,
      cardsMissing: cardsMissing,
      logsSkipped: logsSkipped,
      warnings: warnings,
    );
  }

  String get summary {
    final parts = <String>[
      if (notesAdded > 0) '新增 $notesAdded 篇',
      if (notesUpdated > 0) '更新 $notesUpdated 篇',
      if (notesRemoved > 0) '删除 $notesRemoved 篇',
      if (notesKept > 0) '保留本机 $notesKept 篇',
      if (cardsAdded > 0) '新增 $cardsAdded 张卡',
      if (cardsUpdated > 0) '更新 $cardsUpdated 张卡',
      if (logsAdded > 0) '补 $logsAdded 条日志',
      if (cardsMissing > 0) '跳过 $cardsMissing 张本机没有的卡',
      if (logsSkipped > 0) '跳过 $logsSkipped 条对端日志',
    ];
    return parts.isEmpty ? '没有需要合并的内容' : parts.join(' · ');
  }
}

/// 双向合并（附录 I）：按 notes.uid 认同一篇笔记，updated_at 更新的一侧胜；
/// 卡片 FSRS 状态按「复习次数多、上次复习更晚」取一侧；日志按 (card, 时间, 档位) 去重；
/// 计数器沿用 §10.2 的 max 合并。全程单事务。
class SyncMergeService {
  SyncMergeService(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Future<SyncMergeReport> merge(
    Map<String, dynamic> package, {
    DateTime? now,
    bool preserveActiveSessions = false,
  }) async {
    if (package['format'] == progressFormat) {
      final progress = await mergeProgressOnly(
        _db,
        package,
        now: now,
        preserveActiveSessions: preserveActiveSessions,
      );
      return SyncMergeReport(
        cardsUpdated: progress.cardsUpdated,
        logsAdded: progress.logsAdded,
        countersMerged: progress.countersMerged,
        cardsMissing: progress.cardsMissing,
        logsSkipped: progress.logsSkipped,
        warnings: progress.warnings,
      );
    }
    final manifest = BackupManifest.parse(package);
    if (manifest.formatVersion > backupFormatVersion) {
      throw FormatException('同步包来自更新的版本（format ${manifest.formatVersion}），请先升级 App');
    }
    if (manifest.schemaVersion > backupSchemaVersion) {
      throw FormatException('同步包 schema ${manifest.schemaVersion} 高于本机 $backupSchemaVersion，拒绝合并');
    }
    final at = now ?? DateTime.now().toUtc();
    if (preserveActiveSessions) {
      late SyncMergeReport report;
      await _db.transaction(() async {
        final active = await (_db.select(_db.reviewSessions)
              ..where((t) => t.status.equals(0))
              ..limit(1))
            .get();
        if (active.isNotEmpty) throw const SyncActiveSessionException();
        report = await _merge(package, at);
      });
      return report;
    }
    // 合并会改卡片，先把本地进行中的会话归还，避免预留与状态打架（同 §10.1）。
    // 同 restore：同步合并也会覆盖计数器，本地预留必须全部归还。
    await DriftReviewRepository(
      _db,
    ).closeAllActiveSessions(now: at, forceAll: true);
    late SyncMergeReport report;
    await _db.transaction(() async {
      report = await _merge(package, at);
    });
    return report;
  }

  Future<SyncMergeReport> _merge(Map<String, dynamic> package, DateTime now) async {
    final warnings = <String>[];
    final backupDecks = _rows(package, 'decks');
    final backupNotes = _rows(package, 'notes');
    final backupCards = _rows(package, 'cards');
    final backupLogs = _rows(package, 'review_logs');
    final backupCounters = _rows(package, 'daily_counters');

    final localDecks = await _db.select(_db.decks).get();
    final deckIdByName = <String, int>{
      for (final deck in localDecks)
        if (deck.deletedAt == null) deck.name: deck.id,
    };

    final deckMap = <int, int>{};
    var decksAdded = 0;
    // v3.3：父科目可能排在子科目之后，parent_id 等第一遍落库后再补。
    final pendingParents = <int, int>{};
    for (final row in backupDecks) {
      final oldId = _int(row, 'id');
      if (oldId == null) continue;
      if (_int(row, 'deleted_at') != null) continue;
      final name = _str(row, 'name') ?? '未命名科目';
      final existing = deckIdByName[name];
      if (existing != null) {
        deckMap[oldId] = existing;
        warnings.add('同名科目「$name」合并到本机（保留本机参数）');
        continue;
      }
      final newId = await _db.into(_db.decks).insert(
        DecksCompanion.insert(
          name: name,
          configJson: Value(_str(row, 'config_json') ?? '{}'),
          createdAt: _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
        ),
      );
      deckMap[oldId] = newId;
      deckIdByName[name] = newId;
      decksAdded++;
      final oldParent = _int(row, 'parent_id');
      if (oldParent != null) pendingParents[newId] = oldParent;
    }
    // 父没被同步到（已删/缺失）的子科目留在顶层，不做三层。
    for (final entry in pendingParents.entries) {
      final newParent = deckMap[entry.value];
      if (newParent == null) continue;
      await _db.customStatement(
        'UPDATE decks SET parent_id = ? WHERE id = ?',
        [newParent, entry.key],
      );
    }

    final localNotes = await _db.select(_db.notes).get();
    final byUid = <String, NoteRow>{
      for (final note in localNotes)
        if (note.uid != null) note.uid!: note,
    };
    final byDeckKey = <int, Map<String, NoteRow>>{};
    for (final note in localNotes) {
      (byDeckKey[note.deckId] ??= {})[noteDedupeKey(_fields(note.fieldsJson))] = note;
    }

    final noteMap = <int, int>{};
    final cardMap = <int, int>{};
    var notesAdded = 0, notesUpdated = 0, notesRemoved = 0, notesKept = 0;
    var cardsAdded = 0, cardsUpdated = 0, cardsRemoved = 0;

    final remoteCardsByNote = <int, List<Map<String, dynamic>>>{};
    for (final card in backupCards) {
      final noteId = _int(card, 'note_id');
      if (noteId == null) continue;
      (remoteCardsByNote[noteId] ??= []).add(card);
    }

    for (final row in backupNotes) {
      final oldNoteId = _int(row, 'id');
      final oldDeckId = _int(row, 'deck_id');
      if (oldNoteId == null || oldDeckId == null) continue;
      final newDeckId = deckMap[oldDeckId];
      if (newDeckId == null) {
        warnings.add('笔记 #$oldNoteId 的科目不在本机，已跳过');
        continue;
      }
      final fields = _fields(_str(row, 'fields_json') ?? '{}');
      final key = noteDedupeKey(fields);
      final remoteUid = _str(row, 'uid');
      final remoteUpdated = _int(row, 'updated_at') ?? 0;
      final remoteDeletedAt = _int(row, 'deleted_at');

      var local = remoteUid == null ? null : byUid[remoteUid];
      if (local == null) {
        local = byDeckKey[newDeckId]?[key];
        if (local != null && local.uid == null && remoteUid != null) {
          // 本机旧行没有 uid：按内容认领远端的 uid，之后就能按 uid 对上。
          await _db.customStatement('UPDATE notes SET uid = ? WHERE id = ?', [remoteUid, local.id]);
          byUid[remoteUid] = local;
        }
      }

      if (local == null) {
        if (remoteDeletedAt != null) continue; // 从没见过的删除，不补偿
        final newNoteId = await _db.into(_db.notes).insert(
          NotesCompanion.insert(
            deckId: newDeckId,
            modelType: _str(row, 'model_type') ?? 'basic',
            fieldsJson: _str(row, 'fields_json') ?? '{}',
            tagsJson: Value(_str(row, 'tags_json') ?? '[]'),
            source: _str(row, 'source') ?? 'sync',
            uid: Value(remoteUid ?? _uuid.v4()),
            createdAt: _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
            updatedAt: remoteUpdated == 0 ? now.millisecondsSinceEpoch : remoteUpdated,
          ),
        );
        noteMap[oldNoteId] = newNoteId;
        final inserted = await (_db.select(_db.notes)..where((n) => n.id.equals(newNoteId))).getSingle();
        byUid[inserted.uid ?? ''] = inserted;
        (byDeckKey[newDeckId] ??= {})[key] = inserted;
        notesAdded++;
        cardsAdded += await _mergeCards(
          remoteCards: remoteCardsByNote[oldNoteId] ?? const [],
          localNoteId: newNoteId,
          noteDeckId: newDeckId,
          cardMap: cardMap,
          now: now,
        );
        continue;
      }

      noteMap[oldNoteId] = local.id;

      if (remoteDeletedAt != null) {
        if (remoteDeletedAt > local.updatedAt && local.deletedAt == null) {
          await _db.customStatement(
            'UPDATE notes SET deleted_at = ?, updated_at = ? WHERE id = ?',
            [remoteDeletedAt, remoteDeletedAt, local.id],
          );
          await _db.customStatement(
            'UPDATE cards SET deleted_at = ? WHERE note_id = ? AND deleted_at IS NULL',
            [remoteDeletedAt, local.id],
          );
          notesRemoved++;
        } else {
          notesKept++;
        }
        continue;
      }

      if (remoteUpdated > local.updatedAt) {
        if (local.deletedAt != null) {
          // 本机删了、对端改得更新：按「较新者胜」复活这篇笔记。
          await _db.customStatement('UPDATE notes SET deleted_at = NULL WHERE id = ?', [local.id]);
        }
        await _db.customStatement(
          'UPDATE notes SET model_type = ?, fields_json = ?, tags_json = ?, updated_at = ? WHERE id = ?',
          [
            _str(row, 'model_type') ?? local.modelType,
            _str(row, 'fields_json') ?? local.fieldsJson,
            _str(row, 'tags_json') ?? local.tagsJson,
            remoteUpdated,
            local.id,
          ],
        );
        // 合并进来的正文/标签更新了本机笔记：对应卡片向量作废，后台补齐重算。
        await _db.customStatement(
          'UPDATE cards SET embedding_model_version = NULL WHERE note_id = ?',
          [local.id],
        );
        notesUpdated++;
      } else {
        notesKept++;
      }

      cardsAdded += await _mergeCards(
        remoteCards: remoteCardsByNote[oldNoteId] ?? const [],
        localNoteId: local.id,
        noteDeckId: local.deckId,
        cardMap: cardMap,
        now: now,
      );
    }

    final logs = await _mergeLogs(backupLogs, cardMap, now, warnings);
    final countersMerged = await _mergeCounters(backupCounters, deckMap);

    return SyncMergeReport(
      decksAdded: decksAdded,
      notesAdded: notesAdded,
      notesUpdated: notesUpdated,
      notesRemoved: notesRemoved,
      notesKept: notesKept,
      cardsAdded: cardsAdded,
      cardsUpdated: cardsUpdated,
      cardsRemoved: cardsRemoved,
      logsAdded: logs,
      countersMerged: countersMerged,
      warnings: warnings,
    );
  }

  /// 合并单篇笔记的卡片：本地按 ord 对位；FSRS 取「复习次数多 / 上次复习更晚」的一侧。
  Future<int> _mergeCards({
    required List<Map<String, dynamic>> remoteCards,
    required int localNoteId,
    required int noteDeckId,
    required Map<int, int> cardMap,
    required DateTime now,
  }) async {
    final localCards = await (_db.select(_db.cards)..where((c) => c.noteId.equals(localNoteId))).get();
    final byOrd = <int, CardRow>{for (final card in localCards) card.ord: card};
    var added = 0;
    for (final row in remoteCards) {
      final oldCardId = _int(row, 'id');
      final ord = _int(row, 'ord') ?? 0;
      final remoteDeletedAt = _int(row, 'deleted_at');
      final local = byOrd[ord];
      if (local == null) {
        if (remoteDeletedAt != null) continue;
        final newId = await _db.into(_db.cards).insert(
          CardsCompanion.insert(
            noteId: localNoteId,
            deckId: noteDeckId,
            ord: ord,
            state: _int(row, 'state') ?? 0,
            due: _int(row, 'due') ?? now.millisecondsSinceEpoch,
            stepIdx: Value(_int(row, 'step_idx') ?? 0),
            stability: Value(_double(row, 'stability') ?? 0),
            difficulty: Value(_double(row, 'difficulty') ?? 0),
            fsrsVersion: Value(_str(row, 'fsrs_version')),
            lastReview: Value(_int(row, 'last_review')),
            reps: Value(_int(row, 'reps') ?? 0),
            lapses: Value(_int(row, 'lapses') ?? 0),
            suspended: Value(_int(row, 'suspended') ?? 0),
            buriedUntil: Value(_int(row, 'buried_until')),
            leech: Value(_int(row, 'leech') ?? 0),
            starred: Value(_int(row, 'starred') ?? 0),
          ),
        );
        if (oldCardId != null) cardMap[oldCardId] = newId;
        added++;
        continue;
      }
      if (oldCardId != null) cardMap[oldCardId] = local.id;

      if (remoteDeletedAt != null) {
        if (remoteDeletedAt > (local.deletedAt ?? 0)) {
          await _db.customStatement('UPDATE cards SET deleted_at = ? WHERE id = ?', [remoteDeletedAt, local.id]);
        }
        continue;
      }
      if (local.deletedAt != null) continue; // 本机已删、对端未删：保留本机的删除

      final remoteReps = _int(row, 'reps') ?? 0;
      final remoteLast = _int(row, 'last_review') ?? 0;
      final localLast = local.lastReview ?? 0;
      final remoteWins = remoteReps > local.reps || (remoteReps == local.reps && remoteLast > localLast);
      if (!remoteWins) continue;
      await _db.customStatement(
        '''
        UPDATE cards SET state = ?, due = ?, step_idx = ?, stability = ?, difficulty = ?,
          fsrs_version = ?, last_review = ?, reps = ?, lapses = ?, suspended = ?,
          buried_until = ?, leech = ?, starred = ?
        WHERE id = ?
        ''',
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
    }
    return added;
  }

  /// 日志按 (card, reviewed_at, grade) 去重后补录；卡片缺失时置 NULL 归档（同 §5.6）。
  Future<int> _mergeLogs(
    List<Map<String, dynamic>> rows,
    Map<int, int> cardMap,
    DateTime now,
    List<String> warnings,
  ) async {
    if (rows.isEmpty) return 0;
    final existing = await _db.customSelect('SELECT card_id, reviewed_at, grade FROM review_logs').get();
    final seen = <String>{
      for (final row in existing)
        '${row.read<int?>('card_id') ?? -1}|${row.read<int>('reviewed_at')}|${row.read<int>('grade')}',
    };
    var added = 0;
    var orphaned = 0;
    for (final row in rows) {
      final oldCardId = _int(row, 'card_id');
      final mapped = oldCardId == null ? null : cardMap[oldCardId];
      if (oldCardId != null && mapped == null) orphaned++;
      final reviewedAt = _int(row, 'reviewed_at') ?? now.millisecondsSinceEpoch;
      final grade = _int(row, 'grade') ?? 3;
      final key = '${mapped ?? -1}|$reviewedAt|$grade';
      if (!seen.add(key)) continue;
      await _db.into(_db.reviewLogs).insert(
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
      added++;
    }
    if (orphaned > 0) {
      warnings.add('$orphaned 条日志的对端卡片不在本机，已按孤儿日志归档');
    }
    return added;
  }

  /// 计数器：同日同科目按 max 合并（§10.2），预留列清零。
  Future<int> _mergeCounters(List<Map<String, dynamic>> rows, Map<int, int> deckMap) async {
    var merged = 0;
    for (final row in rows) {
      final date = _str(row, 'date_local');
      final oldDeckId = _int(row, 'deck_id');
      if (date == null || oldDeckId == null) continue;
      final deckId = deckMap[oldDeckId];
      if (deckId == null) continue;
      final localRows = await _db.customSelect(
        'SELECT new_count, review_count FROM daily_counters WHERE date_local = ? AND deck_id = ?',
        variables: [Variable.withString(date), Variable.withInt(deckId)],
        readsFrom: {_db.dailyCounters},
      ).get();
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
      await _db.customStatement(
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
      merged++;
    }
    return merged;
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> json, String table) {
    final raw = json[table];
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map<String, dynamic>) row,
    ];
  }

  Map<String, dynamic> _fields(String json) {
    try {
      final decoded = jsonDecode(json);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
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
}
