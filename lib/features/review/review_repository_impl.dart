import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/format.dart';
import '../cards/models.dart';
import '../decks/models.dart';
import 'fsrs.dart';
import 'queue.dart';
import 'review_repository.dart';

class DriftReviewRepository implements ReviewRepository {
  DriftReviewRepository(this._db);

  final AppDatabase _db;

  static const leaseTtl = Duration(minutes: 5);
  static const renewInterval = Duration(seconds: 30);

  @override
  Future<SessionStart?> startSession({required int deckId, required DateTime now}) {
    return _db.transaction(() async {
      final dateLocal = localDateKey(now);
      await _db.customStatement(
        'INSERT OR IGNORE INTO daily_counters (date_local, deck_id) VALUES (?, ?)',
        [dateLocal, deckId],
      );
      final quota = await _quota(deckId, dateLocal);
      final cfg = await _config(deckId);
      final remaining = quota.reviewRemaining;
      if (remaining <= 0) return null;

      final cap = math.min(cfg.sessionCap, remaining);
      final nowMs = now.millisecondsSinceEpoch;
      final dueRows = await _db.customSelect(
        '''
        SELECT id, due FROM cards
         WHERE deck_id = ? AND deleted_at IS NULL AND suspended = 0
           AND (buried_until IS NULL OR buried_until <= ?)
           AND state IN (1, 2, 3) AND due <= ?
         ORDER BY due ASC LIMIT ?
        ''',
        variables: [
          Variable.withInt(deckId),
          Variable.withInt(nowMs),
          Variable.withInt(nowMs),
          Variable.withInt(cap),
        ],
        readsFrom: {_db.cards},
      ).get();
      final newRows = await _db.customSelect(
        '''
        SELECT id, due FROM cards
         WHERE deck_id = ? AND deleted_at IS NULL AND suspended = 0
           AND (buried_until IS NULL OR buried_until <= ?) AND state = 0
         ORDER BY due ASC LIMIT ?
        ''',
        variables: [Variable.withInt(deckId), Variable.withInt(nowMs), Variable.withInt(cap)],
        readsFrom: {_db.cards},
      ).get();

      final plan = planQueue(
        reviewRemaining: remaining,
        newRemaining: quota.newRemaining,
        sessionCap: cfg.sessionCap,
        dueCards: [
          for (final row in dueRows)
            QueueCandidate(
              cardId: row.read<int>('id'),
              due: DateTime.fromMillisecondsSinceEpoch(row.read<int>('due'), isUtc: true),
            ),
        ],
        newCards: [
          for (final row in newRows)
            QueueCandidate(
              cardId: row.read<int>('id'),
              due: DateTime.fromMillisecondsSinceEpoch(row.read<int>('due'), isUtc: true),
            ),
        ],
      );
      if (plan.isEmpty) return null;

      final sessionId = 's-$nowMs-$deckId-${plan.total}';
      final expiresAt = now.add(leaseTtl);
      await _db.into(_db.reviewSessions).insert(
        ReviewSessionsCompanion.insert(
          id: sessionId,
          deckId: deckId,
          dateLocal: dateLocal,
          startedAt: nowMs,
          expiresAt: expiresAt.millisecondsSinceEpoch,
          status: 0,
          reservedReview: plan.total,
          reservedNew: plan.newCardIds.length,
        ),
      );
      await _db.customStatement(
        'UPDATE daily_counters SET reserved_review = reserved_review + ?, '
        'reserved_new = reserved_new + ? WHERE date_local = ? AND deck_id = ?',
        [plan.total, plan.newCardIds.length, dateLocal, deckId],
      );

      return SessionStart(
        sessionId: sessionId,
        cardIds: [...plan.dueCardIds, ...plan.newCardIds],
        reservedReview: plan.total,
        reservedNew: plan.newCardIds.length,
        expiresAt: expiresAt,
      );
    });
  }

  @override
  Future<DailyQuota> quota({required int deckId, required DateTime now}) async {
    final dateLocal = localDateKey(now);
    await _db.customStatement(
      'INSERT OR IGNORE INTO daily_counters (date_local, deck_id) VALUES (?, ?)',
      [dateLocal, deckId],
    );
    return _quota(deckId, dateLocal);
  }

  Future<DailyQuota> _quota(int deckId, String dateLocal) async {
    final rows = await _db.customSelect(
      'SELECT * FROM daily_counters WHERE date_local = ? AND deck_id = ?',
      variables: [Variable.withString(dateLocal), Variable.withInt(deckId)],
      readsFrom: {_db.dailyCounters},
    ).get();
    final row = rows.first;
    final cfg = await _config(deckId);
    return DailyQuota(
      reviewCount: row.read<int>('review_count'),
      newCount: row.read<int>('new_count'),
      reservedReview: row.read<int>('reserved_review'),
      reservedNew: row.read<int>('reserved_new'),
      reviewPerDay: cfg.reviewPerDay,
      newPerDay: cfg.newPerDay,
    );
  }

  /// 本地次日 0 点（毫秒），bury 到这一天结束。
  int _nextLocalMidnightMs(DateTime at) {
    final local = at.toLocal();
    final tomorrow = DateTime(local.year, local.month, local.day).add(const Duration(days: 1));
    return tomorrow.toUtc().millisecondsSinceEpoch;
  }

  Future<DeckConfig> _config(int deckId) async {
    final row = await (_db.select(_db.decks)..where((t) => t.id.equals(deckId))).getSingle();
    return DeckConfig.parse(row.configJson).config;
  }

  @override
  Future<SubmitOutcome> submitReview({
    required String sessionId,
    required int cardId,
    required Grade grade,
    required DateTime at,
    required int elapsedMs,
  }) {
    return _db.transaction(() async {
      final sessions = await (_db.select(_db.reviewSessions)
            ..where((t) => t.id.equals(sessionId) & t.status.equals(0)))
          .get();
      if (sessions.isEmpty) {
        throw StateError('会话已结束，评分被拒绝');
      }
      final session = sessions.first;

      final rows = await _db.customSelect(
        '''
        SELECT c.*, n.fields_json AS fields_json, n.model_type AS model_type,
               n.tags_json AS tags_json
          FROM cards c JOIN notes n ON n.id = c.note_id
         WHERE c.id = ? AND c.deleted_at IS NULL
        ''',
        variables: [Variable.withInt(cardId)],
        readsFrom: {_db.cards, _db.notes},
      ).get();
      if (rows.isEmpty) throw StateError('卡片不存在或已删除');
      final row = rows.first;
      if (row.read<int>('deck_id') != session.deckId) {
        throw StateError('卡片不属于当前会话的科目');
      }

      final stateBefore = CardState.fromValue(row.read<int>('state'));
      final wasNew = stateBefore == CardState.newCard;
      final lastReviewMs = row.read<int?>('last_review');
      final dueBefore = row.read<int>('due');

      final cfg = await _config(session.deckId);
      final engine = createEngine(cfg);
      final snapshot = FsrsCardSnapshot(
        state: stateBefore,
        stepIdx: row.read<int>('step_idx'),
        stability: row.read<double>('stability') <= 0 ? null : row.read<double>('stability'),
        difficulty: row.read<double>('difficulty') <= 0 ? null : row.read<double>('difficulty'),
        due: DateTime.fromMillisecondsSinceEpoch(dueBefore, isUtc: true),
        lastReview: lastReviewMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(lastReviewMs, isUtc: true),
      );

      final result = engine.review(snapshot, grade: grade, at: at);

      final elapsedDays = lastReviewMs == null
          ? 0.0
          : localCalendarDaysBetween(
              DateTime.fromMillisecondsSinceEpoch(lastReviewMs, isUtc: true),
              at,
            );
      final intervalBeforeMs =
          lastReviewMs == null ? null : math.max(0, dueBefore - lastReviewMs);
      final scheduledDays = lastReviewMs == null && result.state == CardState.learning
          ? result.interval.inSeconds / 86400.0
          : result.interval.inSeconds / 86400.0;

      final lapses = row.read<int>('lapses') + (stateBefore == CardState.review && grade == Grade.again ? 1 : 0);
      final noteId = row.read<int>('note_id');
      final wasLeech = row.read<int>('leech') == 1;
      final triggerLeech = !wasLeech && cfg.leechThreshold > 0 && lapses >= cfg.leechThreshold;
      final suspendForLeech = triggerLeech && cfg.leechAction == LeechAction.suspend;
      await (_db.update(_db.cards)..where((t) => t.id.equals(cardId))).write(
        CardsCompanion(
          state: Value(result.state.value),
          stepIdx: Value(result.stepIdx),
          stability: Value(result.stability),
          difficulty: Value(result.difficulty),
          fsrsVersion: const Value('6'),
          due: Value(result.due.millisecondsSinceEpoch),
          lastReview: Value(at.millisecondsSinceEpoch),
          reps: Value(row.read<int>('reps') + 1),
          lapses: Value(lapses),
          leech: Value(triggerLeech || wasLeech ? 1 : 0),
          suspended: Value(suspendForLeech ? 1 : row.read<int>('suspended')),
        ),
      );

      // V1.1（附录 G）：自动 bury 同笔记的兄弟卡到本地次日 0 点；过期自动解除。
      if (cfg.autoBurySiblings) {
        await (_db.update(_db.cards)
              ..where((t) => t.noteId.equals(noteId) & t.id.equals(cardId).not() & t.deletedAt.isNull()))
            .write(CardsCompanion(buriedUntil: Value(_nextLocalMidnightMs(at))));
      }

      await _db.into(_db.reviewLogs).insert(
        ReviewLogsCompanion.insert(
          cardId: Value(cardId),
          grade: grade.value,
          reviewedAt: at.millisecondsSinceEpoch,
          reviewedLocalDate: localDateKey(at),
          fsrsVersion: '6',
          stateBefore: stateBefore.value,
          stateAfter: result.state.value,
          elapsedMs: elapsedMs,
          elapsedDays: elapsedDays,
          scheduledDays: Value(scheduledDays),
          intervalBeforeMs: Value(intervalBeforeMs),
          stabilityAfter: result.stability,
          difficultyAfter: result.difficulty,
        ),
      );

      // 兜底：即使预留异常未归还，也不允许超过每日总闸（§6.1.1 第 3 条）。
      final counterRow = (await _db.customSelect(
        'SELECT * FROM daily_counters WHERE date_local = ? AND deck_id = ?',
        variables: [Variable.withString(session.dateLocal), Variable.withInt(session.deckId)],
        readsFrom: {_db.dailyCounters},
      ).get()).first;
      if (counterRow.read<int>('review_count') >= cfg.reviewPerDay) {
        throw StateError('已达每日复习上限');
      }

      await _db.customStatement(
        '''
        UPDATE daily_counters
           SET review_count = review_count + 1,
               reserved_review = reserved_review - 1,
               new_count = new_count + ?,
               reserved_new = reserved_new - ?
         WHERE date_local = ? AND deck_id = ?
        ''',
        [wasNew ? 1 : 0, wasNew ? 1 : 0, session.dateLocal, session.deckId],
      );
      await _db.customStatement(
        '''
        UPDATE review_sessions
           SET reserved_review = reserved_review - 1,
               reserved_new = reserved_new - ?
         WHERE id = ?
        ''',
        [wasNew ? 1 : 0, sessionId],
      );

      return SubmitOutcome(result: result, stateBefore: stateBefore, wasNew: wasNew);
    });
  }

  @override
  Future<void> finishSession({required String sessionId, required DateTime now}) async {
    await _db.transaction(() async {
      final rows = await (_db.select(_db.reviewSessions)
            ..where((t) => t.id.equals(sessionId) & t.status.equals(0)))
          .get();
      if (rows.isEmpty) return;
      final session = rows.first;
      final updated = await _db.customUpdate(
        'UPDATE review_sessions SET status = 1, finished_at = ? WHERE id = ? AND status = 0',
        variables: [Variable.withInt(now.millisecondsSinceEpoch), Variable.withString(sessionId)],
        updates: {_db.reviewSessions},
      );
      if (updated != 1) return;
      await _db.customStatement(
        '''
        UPDATE daily_counters
           SET reserved_review = reserved_review - ?,
               reserved_new = reserved_new - ?
         WHERE date_local = ? AND deck_id = ?
        ''',
        [session.reservedReview, session.reservedNew, session.dateLocal, session.deckId],
      );
    });
  }

  @override
  Future<int> expireStaleSessions({required DateTime now}) async {
    final rows = await (_db.select(_db.reviewSessions)
          ..where((t) => t.status.equals(0) & t.expiresAt.isSmallerThanValue(now.millisecondsSinceEpoch)))
        .get();
    var count = 0;
    for (final session in rows) {
      await _db.transaction(() async {
        final updated = await _db.customUpdate(
          'UPDATE review_sessions SET status = 2, finished_at = ? WHERE id = ? AND status = 0',
          variables: [Variable.withInt(now.millisecondsSinceEpoch), Variable.withString(session.id)],
          updates: {_db.reviewSessions},
        );
        if (updated != 1) return;
        await _db.customStatement(
          '''
          UPDATE daily_counters
             SET reserved_review = reserved_review - ?,
                 reserved_new = reserved_new - ?
           WHERE date_local = ? AND deck_id = ?
          ''',
          [session.reservedReview, session.reservedNew, session.dateLocal, session.deckId],
        );
        count++;
      });
    }
    return count;
  }

  @override
  Future<int> closeAllActiveSessions({required DateTime now}) async {
    final rows = await (_db.select(_db.reviewSessions)..where((t) => t.status.equals(0))).get();
    var closed = 0;
    for (final session in rows) {
      await _db.transaction(() async {
        final updated = await _db.customUpdate(
          'UPDATE review_sessions SET status = 2, finished_at = ? WHERE id = ? AND status = 0',
          variables: [
            Variable.withInt(now.millisecondsSinceEpoch),
            Variable.withString(session.id),
          ],
          updates: {_db.reviewSessions},
        );
        if (updated != 1) return;
        await _db.customStatement(
          'UPDATE daily_counters SET reserved_review = reserved_review - ?, '
          'reserved_new = reserved_new - ? WHERE date_local = ? AND deck_id = ?',
          [session.reservedReview, session.reservedNew, session.dateLocal, session.deckId],
        );
        closed++;
      });
    }
    return closed;
  }

  @override
  Future<void> renewLease({required String sessionId, required DateTime now}) async {
    await _db.customUpdate(
      'UPDATE review_sessions SET expires_at = ? WHERE id = ? AND status = 0',
      variables: [
        Variable.withInt(now.add(leaseTtl).millisecondsSinceEpoch),
        Variable.withString(sessionId),
      ],
      updates: {_db.reviewSessions},
    );
  }
}

FsrsEngine createEngine(DeckConfig config) => FsrsV6Engine(config);
