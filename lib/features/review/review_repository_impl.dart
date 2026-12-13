import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/format.dart';
import '../cards/models.dart';
import '../decks/models.dart';
import 'fsrs.dart';
import 'mix_review.dart';
import 'queue.dart';
import 'review_repository.dart';

class DriftReviewRepository implements ReviewRepository {
  DriftReviewRepository(this._db);

  final AppDatabase _db;

  static const leaseTtl = Duration(minutes: 5);
  static const renewInterval = Duration(seconds: 30);

  @override
  Future<SessionStart?> startSession({
    required int deckId,
    required DateTime now,
  }) {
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
      final dueRows = await _db
          .customSelect(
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
          )
          .get();
      final newRows = await _db
          .customSelect(
            '''
        SELECT id, due FROM cards
         WHERE deck_id = ? AND deleted_at IS NULL AND suspended = 0
           AND (buried_until IS NULL OR buried_until <= ?) AND state = 0
         ORDER BY due ASC LIMIT ?
        ''',
            variables: [
              Variable.withInt(deckId),
              Variable.withInt(nowMs),
              Variable.withInt(cap),
            ],
            readsFrom: {_db.cards},
          )
          .get();

      final plan = planQueue(
        reviewRemaining: remaining,
        newRemaining: quota.newRemaining,
        sessionCap: cfg.sessionCap,
        dueCards: [
          for (final row in dueRows)
            QueueCandidate(
              cardId: row.read<int>('id'),
              due: DateTime.fromMillisecondsSinceEpoch(
                row.read<int>('due'),
                isUtc: true,
              ),
            ),
        ],
        newCards: [
          for (final row in newRows)
            QueueCandidate(
              cardId: row.read<int>('id'),
              due: DateTime.fromMillisecondsSinceEpoch(
                row.read<int>('due'),
                isUtc: true,
              ),
            ),
        ],
      );
      if (plan.isEmpty) return null;

      final sessionId = 's-$nowMs-$deckId-${plan.total}';
      final expiresAt = now.add(leaseTtl);
      await _db
          .into(_db.reviewSessions)
          .insert(
            ReviewSessionsCompanion.insert(
              id: sessionId,
              deckId: Value(deckId),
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
  Future<MixSessionStart?> startMixedSession({
    required DateTime now,
    required MixSettings settings,
    List<int>? mixDecks,
  }) {
    return _db.transaction(() async {
      final dateLocal = localDateKey(now);
      final nowMs = now.millisecondsSinceEpoch;

      // 参与混合的科目：用户选的那些；未指定则取所有未删除科目。
      final pick = mixDecks ?? const <int>[];
      final deckRows = await _db
          .customSelect(
            pick.isEmpty
                ? 'SELECT id, name, config_json FROM decks WHERE deleted_at IS NULL ORDER BY id'
                : 'SELECT id, name, config_json FROM decks WHERE deleted_at IS NULL '
                      'AND id IN (${List.filled(pick.length, '?').join(',')}) ORDER BY id',
            variables: [for (final id in pick) Variable.withInt(id)],
            readsFrom: {_db.decks},
          )
          .get();
      if (deckRows.isEmpty) return null;

      final deckIds = <int>[];
      final configs = <DeckConfig>[];
      final deckNames = <int, String>{};
      for (final row in deckRows) {
        final id = row.read<int>('id');
        deckIds.add(id);
        deckNames[id] = row.read<String>('name');
        configs.add(DeckConfig.parse(row.read<String>('config_json')).config);
        // 每一科都要有今日计数器行，否则预留会写空。
        await _db.customStatement(
          'INSERT OR IGNORE INTO daily_counters (date_local, deck_id) VALUES (?, ?)',
          [dateLocal, id],
        );
      }

      // 逐科取候选池。
      final pools = <MixDeckPool>[];
      for (var i = 0; i < deckIds.length; i++) {
        final deckId = deckIds[i];
        final cfg = configs[i];
        final quota = await _quota(deckId, dateLocal);
        final probe = math.max(cfg.sessionCap, 1);
        final dueRows = await _db
            .customSelect(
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
                Variable.withInt(probe),
              ],
              readsFrom: {_db.cards},
            )
            .get();
        final newRows = await _db
            .customSelect(
              '''
          SELECT id, due FROM cards
           WHERE deck_id = ? AND deleted_at IS NULL AND suspended = 0
             AND (buried_until IS NULL OR buried_until <= ?) AND state = 0
           ORDER BY due ASC LIMIT ?
          ''',
              variables: [
                Variable.withInt(deckId),
                Variable.withInt(nowMs),
                Variable.withInt(probe),
              ],
              readsFrom: {_db.cards},
            )
            .get();
        pools.add(
          MixDeckPool(
            deckId: deckId,
            dueCards: [
              for (final r in dueRows)
                QueueCandidate(
                  cardId: r.read<int>('id'),
                  due: DateTime.fromMillisecondsSinceEpoch(
                    r.read<int>('due'),
                    isUtc: true,
                  ),
                ),
            ],
            newCards: [
              for (final r in newRows)
                QueueCandidate(
                  cardId: r.read<int>('id'),
                  due: DateTime.fromMillisecondsSinceEpoch(
                    r.read<int>('due'),
                    isUtc: true,
                  ),
                ),
            ],
            reviewRemaining: quota.reviewRemaining,
            newRemaining: quota.newRemaining,
            sessionCap: cfg.sessionCap,
          ),
        );
      }

      final plan = planMixedQueue(settings: settings, decks: pools);
      if (plan.isEmpty) return null;

      // 契约 §2.2：≥2 个科目有到期卡才该出现入口；只有一科时混合没有意义。
      if (plan.deckCount < 2) return null;

      final sessionId = 'm-$nowMs-${plan.total}';
      final expiresAt = now.add(leaseTtl);
      // 账本：「借了多少」+「有没有真的写进 daily_counters」。
      // 后者是归还时的开关——模式 B 记了账但没写计数器，还原时不能去减。
      final reservedJson = jsonEncode({
        '_counters': plan.countersReserved ? 1 : 0,
        for (final entry in plan.reviewReservedByDeck.entries)
          '${entry.key}': {
            'r': entry.value,
            'n': plan.newReservedByDeck[entry.key] ?? 0,
          },
      });
      await _db
          .into(_db.reviewSessions)
          .insert(
            ReviewSessionsCompanion.insert(
              id: sessionId,
              // NULL = 混合会话（schema v6）。契约原文的「0」撞外键，见 tables.dart 注释。
              deckId: const Value(null),
              dateLocal: dateLocal,
              startedAt: nowMs,
              expiresAt: expiresAt.millisecondsSinceEpoch,
              status: 0,
              reservedReview: plan.reviewTotal,
              reservedNew: plan.newTotal,
              reservedByDeck: Value(reservedJson),
            ),
          );

      // 按科目加预留。
      //
      // 模式 B（independent）**不写 daily_counters**：它有自己的每日上限，
      // 不该占用各科额度。但 reserved_by_deck 里仍如实记下「借了多少」，
      // 结束时才知道给哪一科还多少——这两件事必须分开，否则额度会永久挂死。
      if (plan.countersReserved) {
        for (final entry in plan.reviewReservedByDeck.entries) {
          final newCount = plan.newReservedByDeck[entry.key] ?? 0;
          if (entry.value == 0 && newCount == 0) continue;
          await _db.customStatement(
            'UPDATE daily_counters SET reserved_review = reserved_review + ?, '
            'reserved_new = reserved_new + ? WHERE date_local = ? AND deck_id = ?',
            [entry.value, newCount, dateLocal, entry.key],
          );
        }
      }

      return MixSessionStart(
        sessionId: sessionId,
        cardIds: plan.cardIds,
        cardDeckIds: plan.cardDeckIds,
        deckNames: deckNames,
        reservedReviewByDeck: plan.reviewReservedByDeck,
        reservedNewByDeck: plan.newReservedByDeck,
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
    final rows = await _db
        .customSelect(
          'SELECT * FROM daily_counters WHERE date_local = ? AND deck_id = ?',
          variables: [Variable.withString(dateLocal), Variable.withInt(deckId)],
          readsFrom: {_db.dailyCounters},
        )
        .get();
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

  /// 账本里「这些预留有没有真的写进 daily_counters」。
  ///
  /// 缺省为 true：老数据（v6 刚上线那一版）没有这个键，那时候是写计数器的。
  bool _countersReservedOf(String? raw) {
    if (raw == null || raw.trim().isEmpty) return true;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return true;
      final v = decoded['_counters'];
      return v is num ? v != 0 : true;
    } on FormatException {
      return true;
    }
  }

  /// 解析混合会话按科目拆分的预留：「{"3":{"r":5,"n":1}}」。
  ///
  /// 单科会话这一列是 NULL，返回空表 —— 调用方据此判断「没按科目预留」。
  Map<int, ({int review, int newCards})> _reservedByDeckOf(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const <int, ({int review, int newCards})>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const <int, ({int review, int newCards})>{};
      }
      final out = <int, ({int review, int newCards})>{};
      for (final entry in decoded.entries) {
        // '_counters' 是元信息，不是科目；跳过它（否则 int.tryParse 失败也刚好跳过，
        // 但显式写出来更不容易被后来的改动破坏）。
        if (entry.key.startsWith('_')) continue;
        final deckId = int.tryParse(entry.key);
        final value = entry.value;
        if (deckId == null || value is! Map) continue;
        out[deckId] = (
          review: (value['r'] as num?)?.toInt() ?? 0,
          newCards: (value['n'] as num?)?.toInt() ?? 0,
        );
      }
      return out;
    } on FormatException {
      return const <int, ({int review, int newCards})>{};
    }
  }

  /// 归还一个会话的预留：单科会话走原路，混合会话按科目一一归还。
  ///
  /// 混合会话必须有这一步：它借的是**多个**科目的额度，
  /// 只拿 reserved_review 一个总数去减某科的计数器，会让各科额度永久失衡。
  Future<void> _releaseReservations({
    required String dateLocal,
    required int? deckId,
    required int reservedReview,
    required int reservedNew,
    required String? reservedByDeck,
  }) async {
    // 模式 B 的会话记了账但没写计数器：直接返回，别把别人的额度减掉。
    if (!_countersReservedOf(reservedByDeck)) return;
    final perDeck = _reservedByDeckOf(reservedByDeck);
    if (perDeck.isEmpty) {
      // 单科会话（或混合但没拆分记录的旧数据）：退回原来的「按会话科目一次性归还」。
      if (deckId == null) return;
      // 同样要 MAX(0, ...)：真机上出现过清理残留会话把 reserved_review 减成 -5 ——
      // 那条会话当初只加过一次预留，却按 reserved_review 全额减。
      // 负数会让「今日剩余」虚高（剩余 = 上限 − 已用 − 预留），比不还对用户更糟。
      await _db.customStatement(
        'UPDATE daily_counters '
        '   SET reserved_review = MAX(0, reserved_review - ?), '
        '       reserved_new = MAX(0, reserved_new - ?) '
        ' WHERE date_local = ? AND deck_id = ?',
        [reservedReview, reservedNew, dateLocal, deckId],
      );
      return;
    }
    for (final entry in perDeck.entries) {
      if (entry.value.review == 0 && entry.value.newCards == 0) continue;
      // MAX(0, ...)：模式 B 从没往 daily_counters 加过预留，
      // 直接减会变成负数；负数会让「今日剩余」虚高，比不还对用户更糟。
      await _db.customStatement(
        'UPDATE daily_counters '
        '   SET reserved_review = MAX(0, reserved_review - ?), '
        '       reserved_new = MAX(0, reserved_new - ?) '
        ' WHERE date_local = ? AND deck_id = ?',
        [entry.value.review, entry.value.newCards, dateLocal, entry.key],
      );
    }
  }

  /// 本地次日 0 点（毫秒），bury 到这一天结束。
  int _nextLocalMidnightMs(DateTime at) {
    final local = at.toLocal();
    final tomorrow = DateTime(
      local.year,
      local.month,
      local.day,
    ).add(const Duration(days: 1));
    return tomorrow.toUtc().millisecondsSinceEpoch;
  }

  Future<DeckConfig> _config(int deckId) async {
    final row = await (_db.select(
      _db.decks,
    )..where((t) => t.id.equals(deckId))).getSingle();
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
      final sessions = await (_db.select(
        _db.reviewSessions,
      )..where((t) => t.id.equals(sessionId) & t.status.equals(0))).get();
      if (sessions.isEmpty) {
        throw StateError('会话已结束，评分被拒绝');
      }
      final session = sessions.first;

      final rows = await _db
          .customSelect(
            '''
        SELECT c.*, n.fields_json AS fields_json, n.model_type AS model_type,
               n.tags_json AS tags_json
          FROM cards c JOIN notes n ON n.id = c.note_id
         WHERE c.id = ? AND c.deleted_at IS NULL
        ''',
            variables: [Variable.withInt(cardId)],
            readsFrom: {_db.cards, _db.notes},
          )
          .get();
      if (rows.isEmpty) throw StateError('卡片不存在或已删除');
      final row = rows.first;
      // 混合会话的 deck_id 是 NULL：它就该跨科目，不能拿会话的科目去卡。
      final sessionDeckId = session.deckId;
      final cardDeckId = row.read<int>('deck_id');
      if (sessionDeckId != null && cardDeckId != sessionDeckId) {
        throw StateError('卡片不属于当前会话的科目');
      }

      final stateBefore = CardState.fromValue(row.read<int>('state'));
      final wasNew = stateBefore == CardState.newCard;
      final lastReviewMs = row.read<int?>('last_review');
      final dueBefore = row.read<int>('due');

      // 用**卡片所属科目**的参数：混合会话跨科，各科的 retention/steps 各不相同。
      final cfg = await _config(cardDeckId);
      final engine = createEngine(cfg);
      final snapshot = FsrsCardSnapshot(
        state: stateBefore,
        stepIdx: row.read<int>('step_idx'),
        stability: row.read<double>('stability') <= 0
            ? null
            : row.read<double>('stability'),
        difficulty: row.read<double>('difficulty') <= 0
            ? null
            : row.read<double>('difficulty'),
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
      final intervalBeforeMs = lastReviewMs == null
          ? null
          : math.max(0, dueBefore - lastReviewMs);
      final scheduledDays =
          lastReviewMs == null && result.state == CardState.learning
          ? result.interval.inSeconds / 86400.0
          : result.interval.inSeconds / 86400.0;

      final lapses =
          row.read<int>('lapses') +
          (stateBefore == CardState.review && grade == Grade.again ? 1 : 0);
      final noteId = row.read<int>('note_id');
      final wasLeech = row.read<int>('leech') == 1;
      final triggerLeech =
          !wasLeech && cfg.leechThreshold > 0 && lapses >= cfg.leechThreshold;
      final suspendForLeech =
          triggerLeech && cfg.leechAction == LeechAction.suspend;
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
        await (_db.update(_db.cards)..where(
              (t) =>
                  t.noteId.equals(noteId) &
                  t.id.equals(cardId).not() &
                  t.deletedAt.isNull(),
            ))
            .write(
              CardsCompanion(buriedUntil: Value(_nextLocalMidnightMs(at))),
            );
      }

      await _db
          .into(_db.reviewLogs)
          .insert(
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
      //
      // 混合会话下计数器按**卡片所属科目**算：混合复习不占用某科的「复习名额」
      // （模式 B），但仍要尊重该科自己的每日总闸，否则绕过上限就是数据被悄悄放大。
      final counterRow =
          (await _db
                  .customSelect(
                    'SELECT * FROM daily_counters WHERE date_local = ? AND deck_id = ?',
                    variables: [
                      Variable.withString(session.dateLocal),
                      Variable.withInt(cardDeckId),
                    ],
                    readsFrom: {_db.dailyCounters},
                  )
                  .get())
              .first;
      final wasMixed = sessionDeckId == null;
      // 「这一科到底有没有被预留」要同时看两件事：
      //   1. 账本里这科借了多少（数量，不是 key 是否存在）
      //   2. 这些预留有没有真的写进 daily_counters（模式 B 就没写）
      final countersReserved = _countersReservedOf(session.reservedByDeck);
      final reservedForCard = _reservedByDeckOf(
        session.reservedByDeck,
      )[cardDeckId];
      final alwaysReserved = sessionDeckId == null
          ? (countersReserved &&
                reservedForCard != null &&
                reservedForCard.review > 0)
          : true;
      // 模式 B：既没预留、也不该被 reviewPerDay 卡住（它有独立上限）。
      // 但 review_count 照常 +1 —— 总览「今日复习」读的就是它，统计口径不能变。
      final skipTotalGuard = wasMixed && !alwaysReserved;
      if (!skipTotalGuard &&
          counterRow.read<int>('review_count') >= cfg.reviewPerDay) {
        throw StateError('已达每日复习上限');
      }

      // review_count 永远 +1（统计口径）；reserved 只在该科确实被预留时 -1。
      // 模式 B 下没有预留，硬减会把 reserved 变负。
      final decrement = alwaysReserved ? 1 : 0;
      await _db.customStatement(
        '''
        UPDATE daily_counters
           SET review_count = review_count + 1,
               reserved_review = reserved_review - ?,
               new_count = new_count + ?,
               reserved_new = reserved_new - ?
         WHERE date_local = ? AND deck_id = ?
        ''',
        [
          wasNew ? decrement : decrement,
          wasNew ? 1 : 0,
          wasNew ? decrement : 0,
          session.dateLocal,
          cardDeckId,
        ],
      );
      await _db.customStatement(
        '''
        UPDATE review_sessions
           SET reserved_review = reserved_review - ?,
               reserved_new = reserved_new - ?
         WHERE id = ?
        ''',
        [decrement, wasNew ? decrement : 0, sessionId],
      );

      return SubmitOutcome(
        result: result,
        stateBefore: stateBefore,
        wasNew: wasNew,
      );
    });
  }

  @override
  Future<void> finishSession({
    required String sessionId,
    required DateTime now,
  }) async {
    await _db.transaction(() async {
      final rows = await (_db.select(
        _db.reviewSessions,
      )..where((t) => t.id.equals(sessionId) & t.status.equals(0))).get();
      if (rows.isEmpty) return;
      final session = rows.first;
      final updated = await _db.customUpdate(
        'UPDATE review_sessions SET status = 1, finished_at = ? WHERE id = ? AND status = 0',
        variables: [
          Variable.withInt(now.millisecondsSinceEpoch),
          Variable.withString(sessionId),
        ],
        updates: {_db.reviewSessions},
      );
      if (updated != 1) return;
      await _releaseReservations(
        dateLocal: session.dateLocal,
        deckId: session.deckId,
        reservedReview: session.reservedReview,
        reservedNew: session.reservedNew,
        reservedByDeck: session.reservedByDeck,
      );
    });
  }

  @override
  Future<int> expireStaleSessions({required DateTime now}) async {
    final rows =
        await (_db.select(_db.reviewSessions)..where(
              (t) =>
                  t.status.equals(0) &
                  t.expiresAt.isSmallerThanValue(now.millisecondsSinceEpoch),
            ))
            .get();
    var count = 0;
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
        await _releaseReservations(
          dateLocal: session.dateLocal,
          deckId: session.deckId,
          reservedReview: session.reservedReview,
          reservedNew: session.reservedNew,
          reservedByDeck: session.reservedByDeck,
        );
        count++;
      });
    }
    return count;
  }

  @override
  Future<int> closeAllActiveSessions({required DateTime now}) async {
    final rows = await (_db.select(
      _db.reviewSessions,
    )..where((t) => t.status.equals(0))).get();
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
        await _releaseReservations(
          dateLocal: session.dateLocal,
          deckId: session.deckId,
          reservedReview: session.reservedReview,
          reservedNew: session.reservedNew,
          reservedByDeck: session.reservedByDeck,
        );
        closed++;
      });
    }
    return closed;
  }

  @override
  Future<void> renewLease({
    required String sessionId,
    required DateTime now,
  }) async {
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
