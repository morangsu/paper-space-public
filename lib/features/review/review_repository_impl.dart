import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/format.dart';
import '../cards/models.dart';
import 'card_snapshot.dart';
import '../decks/deck_tree.dart';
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
    List<int>? scopeIds,
    int extraNew = 0,
  }) {
    // 取卡范围：v3.3 起父科目的复习队列**合并子科目**（契约 §2.13 决策 A）。
    // 没传 scopeIds 就是老语义（只有这一科），旧调用与旧测试不受影响。
    final scope = _normalizeScope(deckId, scopeIds);
    final deckFilter =
        ' AND deck_id IN ${deckScopePlaceholders(scope)}';
    final deckVars = <Variable<Object>>[
      for (final id in scope) Variable.withInt(id),
    ];
    return _db.transaction(() async {
      final dateLocal = localDateKey(now);
      // 每个参与取卡的科目都要有今日计数器行：评分时按**卡片所属科目**查它
      // 做总闸校验（reviewCount >= reviewPerDay），行不存在会 .first 抛
      // 「Bad state: No element」。预留仍只记在会话的 deck_id 那一行上。
      for (final id in scope) {
        await _db.customStatement(
          'INSERT OR IGNORE INTO daily_counters (date_local, deck_id) VALUES (?, ?)',
          [dateLocal, id],
        );
      }
      final quota = await _quota(deckId, dateLocal, scope: scope);
      final cfg = await _config(deckId);
      final remaining = quota.reviewRemaining;
      if (remaining <= 0) return null;

      final cap = math.min(cfg.sessionCap, remaining);
      final nowMs = now.millisecondsSinceEpoch;
      final dueRows = await _db
          .customSelect(
            '''
        SELECT id, due FROM cards
         WHERE deleted_at IS NULL AND suspended = 0$deckFilter
           AND (buried_until IS NULL OR buried_until <= ?)
           AND state IN (1, 2, 3) AND due <= ?
         ORDER BY due ASC LIMIT ?
        ''',
            variables: [
              ...deckVars,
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
         WHERE deleted_at IS NULL AND suspended = 0$deckFilter
           AND (buried_until IS NULL OR buried_until <= ?) AND state = 0
         ORDER BY due ASC LIMIT ?
        ''',
            variables: [
              ...deckVars,
              Variable.withInt(nowMs),
              Variable.withInt(cap),
            ],
            readsFrom: {_db.cards},
          )
          .get();

      // v3.8「再学 N 张新卡」：只把**新卡额度**临时加上去。
      // reviewRemaining 保持原样 —— 每日复习总闸不放宽（见接口注释）。
      final plan = planQueue(
        reviewRemaining: remaining,
        newRemaining: quota.newRemaining + (extraNew > 0 ? extraNew : 0),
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
              // v3.3：会话 = 这个 scope（父 + 子科目）。留一份科目清单，
              // 评分时据此判「这张卡属于本次会话」——只认 deck_id 一列的话，
              // 选中父科目取到的子科目卡一评分就报「不属于当前科目」。
              // 计数器 _counters 置 0：预留本来就只记在父科目的行上，
              // 这一列在这里只当清单用，归还仍按会话的 deck_id 走单科路径。
              reservedByDeck: Value(
                scope.length > 1 ? jsonEncode({'scope': scope}) : null,
              ),
              // v3.15：把本轮队列存进会话行，供「同一天内」中断恢复。
              // 不存的话队列只活在内存里，进程一被杀就丢了。
              cardIdsJson: Value(
                jsonEncode([...plan.dueCardIds, ...plan.newCardIds]),
              ),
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
    List<int> Function(int deckId)? scopeOfDeck,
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

      // v3.16：开新一批之前，先把**今天还开着、但恢复不了**的混合会话关掉并归还预留。
      //
      // 走到这里说明 resumableMixedSession 没找到可用的（队列为空 / 已全部评完 /
      // 老会话根本没存队列）。这些会话停在 status=0 会一直占着各科的
      // reserved_review，直到 5 分钟租约过期——而 v3.15 起启动清理只关
      // 「不是今天」的，所以当天反复进出就会一直累加
      // （真机实测：deck 4 的 reserved_review 从 57 涨到 77）。
      //
      // 顺序是「先关旧的、再算新的额度」，否则新一批的 quota 还会看到旧预留。
      final staleSessions = await (_db.select(_db.reviewSessions)..where(
            (t) =>
                t.deckId.isNull() &
                t.dateLocal.equals(dateLocal) &
                t.status.equals(0),
          ))
          .get();
      for (final stale in staleSessions) {
        final updated = await _db.customUpdate(
          'UPDATE review_sessions SET status = 2, finished_at = ? '
          'WHERE id = ? AND status = 0',
          variables: [
            Variable.withInt(nowMs),
            Variable.withString(stale.id),
          ],
          updates: {_db.reviewSessions},
        );
        if (updated != 1) continue;
        await _releaseReservations(
          dateLocal: stale.dateLocal,
          deckId: stale.deckId,
          reservedReview: stale.reservedReview,
          reservedNew: stale.reservedNew,
          reservedByDeck: stale.reservedByDeck,
        );
      }

      final deckIds = <int>[];
      final configs = <DeckConfig>[];
      final deckNames = <int, String>{};
      // v3.9：每个科目取卡时要扫的 deck_id 集合。
      // 没传 scopeOfDeck 就是「只有它自己」（旧语义）；传了就展开成父+子。
      final scopes = <List<int>>[];
      for (final row in deckRows) {
        final id = row.read<int>('id');
        deckIds.add(id);
        deckNames[id] = row.read<String>('name');
        configs.add(DeckConfig.parse(row.read<String>('config_json')).config);
        final scope = scopeOfDeck == null
            ? <int>[id]
            : _normalizeScope(id, scopeOfDeck(id));
        scopes.add(scope);
        // 集合里的每一科都要有今日计数器行，否则预留会写空。
        for (final scopedId in scope) {
          await _db.customStatement(
            'INSERT OR IGNORE INTO daily_counters (date_local, deck_id) VALUES (?, ?)',
            [dateLocal, scopedId],
          );
        }
      }

      // 逐科取候选池。
      final pools = <MixDeckPool>[];
      for (var i = 0; i < deckIds.length; i++) {
        final deckId = deckIds[i];
        final cfg = configs[i];
        final scope = scopes[i];
        final scopeFilter = ' AND deck_id IN ${deckScopePlaceholders(scope)}';
        final scopeVars = <Variable<Object>>[
          for (final id in scope) Variable.withInt(id),
        ];
        // 额度按整组汇总：父科目配置的上限结算全部子科目的已用量
        // （与单科复习页 startSession 的口径一致）。
        final quota = await _quota(deckId, dateLocal, scope: scope);
        final probe = math.max(cfg.sessionCap, 1);
        final dueRows = await _db
            .customSelect(
              '''
          SELECT id, due FROM cards
           WHERE deleted_at IS NULL AND suspended = 0$scopeFilter
             AND (buried_until IS NULL OR buried_until <= ?)
             AND state IN (1, 2, 3) AND due <= ?
           ORDER BY due ASC LIMIT ?
          ''',
              variables: [
                ...scopeVars,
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
           WHERE deleted_at IS NULL AND suspended = 0$scopeFilter
             AND (buried_until IS NULL OR buried_until <= ?) AND state = 0
           ORDER BY due ASC LIMIT ?
          ''',
              variables: [
                ...scopeVars,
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

      // 会话 id 用时间戳，但同一毫秒内开两次会撞主键
      // （真机上是「杀进程后立刻重进」；测试里连续调用也会撞）。
      // 撞了就让 id 加后缀，不让整个开批失败。
      var sessionId = 'm-$nowMs-${plan.total}';
      for (var bump = 1;; bump++) {
        final clash = await (_db.select(_db.reviewSessions)
              ..where((t) => t.id.equals(sessionId)))
            .getSingleOrNull();
        if (clash == null) break;
        sessionId = 'm-$nowMs-${plan.total}-$bump';
      }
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
              // v3.16：混合队列 + 每张卡的科目，供「同一天内」中断恢复。
              //
              // 之前这一列**从来没被写过**（tables.dart 里写了注释、加了列，
              // 但 startMixedSession 没接上），所以混合会话退出再进就是新开一批：
              // 上一批的预留留在库里等 5 分钟租约过期才归还，来回进出几次
              // 各科 reserved_review 就按「次数 × 会话上限」叠加，当天额度被吃光。
              //
              // 存科目名是为了恢复时不用再查一次库就能画科目胶囊与「已完成」提示。
              mixQueueJson: Value(
                jsonEncode({
                  'cardIds': plan.cardIds,
                  'deckIds': plan.cardDeckIds,
                  'deckNames': {
                    for (final entry in deckNames.entries)
                      '${entry.key}': entry.value,
                  },
                }),
              ),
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
  Future<DailyQuota> quota({
    required int deckId,
    required DateTime now,
    List<int>? scopeIds,
  }) async {
    final dateLocal = localDateKey(now);
    await _db.customStatement(
      'INSERT OR IGNORE INTO daily_counters (date_local, deck_id) VALUES (?, ?)',
      [dateLocal, deckId],
    );
    return _quota(
      deckId,
      dateLocal,
      scope: _normalizeScope(deckId, scopeIds),
    );
  }

  /// 取卡范围规范化：始终含 [deckId] 本身，去重，空表退化成单科。
  List<int> _normalizeScope(int deckId, List<int>? scopeIds) {
    if (scopeIds == null || scopeIds.isEmpty) return [deckId];
    final out = <int>[deckId];
    final seen = <int>{deckId};
    for (final id in scopeIds) {
      if (seen.add(id)) out.add(id);
    }
    return out;
  }

  /// 今日额度。[`scope`] 含多个科目时**已用/预留按整个 scope 汇总**，
  /// 上限仍取 [deckId] 自己的配置——这正是契约 §2.13
  /// 「今日进度按当前选中节点（含所有子节点）」的算法。
  Future<DailyQuota> _quota(
    int deckId,
    String dateLocal, {
    List<int>? scope,
  }) async {
    final ids = scope ?? [deckId];
    final rows = await _db
        .customSelect(
          'SELECT COALESCE(SUM(review_count), 0) AS review_count, '
          '       COALESCE(SUM(new_count), 0) AS new_count, '
          '       COALESCE(SUM(reserved_review), 0) AS reserved_review, '
          '       COALESCE(SUM(reserved_new), 0) AS reserved_new '
          '  FROM daily_counters WHERE date_local = ? '
          '   AND deck_id IN ${deckScopePlaceholders(ids)}',
          variables: [
            Variable.withString(dateLocal),
            for (final id in ids) Variable.withInt(id),
          ],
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

  /// 账本里记的取卡范围（v3.3 单科会话的父 + 子科目）。
  ///
  /// 没记（老会话、或本来就只有一科）时返回 null，调用方退回 deck_id。
  List<int>? _scopeOf(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final scope = decoded['scope'];
      if (scope is! List) return null;
      final out = <int>[];
      for (final item in scope) {
        if (item is int) out.add(item);
      }
      return out.isEmpty ? null : out;
    } on FormatException {
      return null;
    }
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
        // '_counters' / 'scope' 是元信息，不是科目；跳过它们
        // （否则 int.tryParse 失败也刚好跳过，但显式写出来更不容易被后来的改动破坏）。
        if (entry.key.startsWith('_') || entry.key == 'scope') continue;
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
      // v3.3：单科会话时按 scope 判（父科目的会话本来就会取到子科目的卡）；
      // 混合会话 deck_id 是 NULL，它就该跨科目，不卡。
      final allowedScope =
          _scopeOf(session.reservedByDeck) ?? [?sessionDeckId];
      if (allowedScope.isNotEmpty && !allowedScope.contains(cardDeckId)) {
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
  Future<SessionResume?> resumableSession({
    required int deckId,
    required DateTime now,
    List<int>? scopeIds,
  }) async {
    final dateLocal = localDateKey(now);
    // 只找**今天**、这一科、还开着、且存过队列的会话。
    final rows = await (_db.select(_db.reviewSessions)
          ..where(
            (t) =>
                t.deckId.equals(deckId) &
                t.dateLocal.equals(dateLocal) &
                t.status.equals(0),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(1))
        .get();
    if (rows.isEmpty) return null;
    final session = rows.first;
    final raw = session.cardIdsJson;
    if (raw == null || raw.isEmpty) return null;

    final List<int> queue;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      queue = [for (final v in decoded) if (v is int) v];
    } on FormatException {
      return null;
    }
    if (queue.isEmpty) return null;

    // 剔除本轮内**已经评过**的卡。
    //
    // 用 reviewed_at >= started_at 圈出「本轮」的日志：同一张卡上一轮也
    // 复过的话，旧日志不该让它被误判成"已做"。这样「还剩 N 张」是真数字。
    final doneRows = await _db
        .customSelect(
          'SELECT DISTINCT card_id FROM review_logs '
          'WHERE reviewed_at >= ? AND card_id IS NOT NULL',
          variables: [Variable.withInt(session.startedAt)],
          readsFrom: {_db.reviewLogs},
        )
        .get();
    final done = {for (final r in doneRows) r.read<int>('card_id')};
    final remaining = [for (final id in queue) if (!done.contains(id)) id];

    // 全都做完了就不算「可恢复」——那是该正常结束的会话，
    // 恢复它只会给用户一个空队列。
    if (remaining.isEmpty) return null;

    return SessionResume(
      sessionId: session.id,
      cardIds: remaining,
      remaining: remaining.length,
      total: queue.length,
    );
  }

  @override
  Future<MixSessionResume?> resumableMixedSession({
    required DateTime now,
  }) async {
    final dateLocal = localDateKey(now);
    // 混合会话的 deck_id 是 NULL——这正是「不属于任何单科」的表达。
    final rows = await (_db.select(_db.reviewSessions)..where(
          (t) =>
              t.deckId.isNull() &
              t.dateLocal.equals(dateLocal) &
              t.status.equals(0),
        ))
        .get();
    if (rows.isEmpty) return null;

    // 可能同时有几条（旧的自动清理只关「不是今天」的，当天会累积）。
    // 取最新的那条：它是用户最后停留的一批。
    rows.sort((a, b) => b.startedAt.compareTo(a.startedAt));

    for (final session in rows) {
      final raw = session.mixQueueJson;
      if (raw == null || raw.isEmpty) continue;
      final parsed = _parseMixQueue(raw);
      if (parsed == null || parsed.cardIds.isEmpty) continue;
      final cardIds = parsed.cardIds;
      final deckIds = parsed.deckIds;

      // 剔除本轮内已评分的卡（同单科口径：reviewed_at >= started_at）。
      final doneRows = await _db
          .customSelect(
            'SELECT DISTINCT card_id FROM review_logs '
            'WHERE reviewed_at >= ? AND card_id IS NOT NULL',
            variables: [Variable.withInt(session.startedAt)],
            readsFrom: {_db.reviewLogs},
          )
          .get();
      final done = {for (final r in doneRows) r.read<int>('card_id')};

      final keepCards = <int>[];
      final keepDecks = <int>[];
      for (var i = 0; i < cardIds.length; i++) {
        if (done.contains(cardIds[i])) continue;
        keepCards.add(cardIds[i]);
        keepDecks.add(i < deckIds.length ? deckIds[i] : 0);
      }
      if (keepCards.isEmpty) continue;

      final names = <int, String>{};
      for (final entry in parsed.deckNames.entries) {
        names[entry.key] = entry.value;
      }

      return MixSessionResume(
        sessionId: session.id,
        cardIds: keepCards,
        cardDeckIds: keepDecks,
        deckNames: names,
        reservedReviewByDeck: {
          for (final entry in _reservedByDeckOf(session.reservedByDeck).entries)
            entry.key: entry.value.review,
        },
        reservedNewByDeck: {
          for (final entry in _reservedByDeckOf(session.reservedByDeck).entries)
            entry.key: entry.value.newCards,
        },
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          session.expiresAt,
          isUtc: true,
        ),
        remaining: keepCards.length,
        total: cardIds.length,
      );
    }
    return null;
  }

  /// 解析 `mix_queue_json`。坏数据一律返回 null（当作「不可恢复」），
  /// 让调用方安静地开新一批，而不是抛异常把复习页变成错误页。
  ({List<int> cardIds, List<int> deckIds, Map<int, String> deckNames})?
  _parseMixQueue(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final cards = decoded['cardIds'];
      if (cards is! List) return null;
      final decks = decoded['deckIds'];
      final names = decoded['deckNames'];
      return (
        cardIds: [for (final v in cards) if (v is int) v],
        deckIds: [for (final v in decks is List ? decks : const []) if (v is int) v],
        deckNames: {
          if (names is Map)
            for (final entry in names.entries)
              if (int.tryParse('${entry.key}') != null)
                int.parse('${entry.key}'): '${entry.value}',
        },
      );
    } on FormatException {
      return null;
    }
  }

  @override
  Future<CardSnapshot> snapshotOf(int cardId) async {
    final rows = await (_db.select(
      _db.cards,
    )..where((t) => t.id.equals(cardId))).get();
    if (rows.isEmpty) throw StateError('卡片不存在');
    return CardSnapshot.fromRow(rows.first);
  }

  /// 撤销刚刚的一次评分（v3.14）。
  ///
  /// ## 为什么要恢复五处，而不是只改卡片
  ///
  /// 一次 [submitReview] 在同一个事务里动了这些地方：
  ///   1. `cards`：state/step_idx/stability/difficulty/due/last_review/reps/lapses/leech
  ///   2. `review_logs`：插了一条新日志
  ///   3. `daily_counters`：review_count/new_count +1，reserved_* -1
  ///   4. `review_sessions`：reserved_* -1
  ///   5. 兄弟卡的 `buried_until`（autoBurySiblings 打开时）
  ///
  /// 少恢复任何一处数据就自相矛盾：只改卡片不动日志，统计会把撤销掉的那次
  /// 算进正确率；不动计数器，用户等于白拿一次额度。
  ///
  /// ## 为什么用外部传进来的 [snapshot]
  ///
  /// `review_logs` 只存 `stability_after` / `difficulty_after`，
  /// **评分前的值没有存**。第一版想「恢复成上一条日志的值」，那是错的：
  /// 新卡首评时上一条根本不存在，经历过 learning 步骤时也回不到原值——
  /// 结果是把卡片推进一个从未存在过的状态。
  /// 所以由调用方在评分前读出整行，撤销时按快照逐字段写回。
  ///
  /// ## 只允许撤销最后一条
  ///
  /// 历史日志一旦被后续评分叠上去，回滚中间那条要重算整条 FSRS 链，
  /// 风险远大于收益。所以只支持「刚点错，立刻撤」，用 [reviewedAt]
  /// 精确匹配最新日志来保证。
  @override
  Future<int> undoLastReview({
    required String sessionId,
    required int cardId,
    required DateTime reviewedAt,
    required CardSnapshot snapshot,
    required List<int> siblingCardIds,
  }) async {
    return _db.transaction(() async {
      // 1) 找到要撤销的日志，确认它确实是这张卡最新的一条。
      final logs = await (_db.select(_db.reviewLogs)
            ..where((t) => t.cardId.equals(cardId))
            ..orderBy([(t) => OrderingTerm.desc(t.reviewedAt)])
            ..limit(1))
          .get();
      if (logs.isEmpty) throw StateError('没有可撤销的复习记录');
      final log = logs.first;
      if (log.reviewedAt != reviewedAt.millisecondsSinceEpoch) {
        throw StateError('只能撤销最后一次评分');
      }

      // 2) 卡片按快照逐字段写回——撤销后与评分前完全一致。
      await (_db.update(_db.cards)..where((t) => t.id.equals(cardId))).write(
        snapshot.toCompanion(),
      );

      // 3) 删掉那条日志。
      await (_db.delete(_db.reviewLogs)..where((t) => t.id.equals(log.id)))
          .go();

      // 4) 兄弟卡解除自动埋藏（submitReview 里埋的，撤销要清掉）。
      //    只清这一批 id，不碰用户自己手动埋的其它卡。
      if (siblingCardIds.isNotEmpty) {
        await (_db.update(_db.cards)..where(
              (t) => t.id.isIn(siblingCardIds) & t.buriedUntil.isNotNull(),
            ))
            .write(const CardsCompanion(buriedUntil: Value(null)));
      }

      // 5) 计数器与预留回退：与 submitReview 的 UPDATE 完全镜像。
      final sessions = await (_db.select(
        _db.reviewSessions,
      )..where((t) => t.id.equals(sessionId))).get();
      if (sessions.isNotEmpty) {
        final session = sessions.first;
        final cardRows = await (_db.select(
          _db.cards,
        )..where((t) => t.id.equals(cardId))).get();
        if (cardRows.isNotEmpty) {
          final deckId = cardRows.first.deckId;
          final wasNew = log.stateBefore == CardState.newCard.value;
          // 与 submitReview 的 alwaysReserved 完全镜像：
          // 混合会话的模式 B 只记账本、没写 daily_counters，撤销时不能去加
          // reserved_review（否则预留凭空 +1，额度被吃掉）。
          //
          // 旧写法用 `card.deckId != null || reservedByDeck.contains('"id"')`：
          // 模式 B 的账本里同样有该科 key（只是 _counters=0），会被误判成
          // 「有预留」→ reserved_review 被多加 1，真机验证能复现。
          final reservedForCard =
              _reservedByDeckOf(session.reservedByDeck)[deckId];
          final alwaysReserved = session.deckId != null ||
              (_countersReservedOf(session.reservedByDeck) &&
                  reservedForCard != null &&
                  reservedForCard.review > 0);
          final decrement = alwaysReserved ? 1 : 0;

          await _db.customStatement(
            '''
            UPDATE daily_counters
               SET review_count = MAX(0, review_count - 1),
                   reserved_review = reserved_review + ?,
                   new_count = MAX(0, new_count - ?),
                   reserved_new = reserved_new + ?
             WHERE date_local = ? AND deck_id = ?
            ''',
            [
              decrement,
              wasNew ? 1 : 0,
              wasNew ? decrement : 0,
              session.dateLocal,
              deckId,
            ],
          );
          await _db.customStatement(
            '''
            UPDATE review_sessions
               SET reserved_review = reserved_review + ?,
                   reserved_new = reserved_new + ?
             WHERE id = ?
            ''',
            [decrement, wasNew ? decrement : 0, sessionId],
          );
        }
      }

      return cardId;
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
  Future<int> closeAllActiveSessions({
    required DateTime now,
    bool forceAll = false,
  }) async {
    // v3.15：**今天的会话不关**，保留下来供中断恢复。
    //
    // 原来的实现无条件关掉所有 status=0 的会话。那样确实修掉了
    // 「预留永远挂着」的老 bug，但也把「本轮还剩哪几张」一起丢了——
    // 用户切出去接个电话回来，进度就没了。
    //
    // 现在只关「不是今天」的：昨天的会话今天本来就该作废（队列可能已过期），
    // 而且它们的额度必须归还，否则昨天的预留会一直占着今天的名额。
    final today = localDateKey(now);
    final rows = await (_db.select(_db.reviewSessions)..where(
          (t) => forceAll
              ? t.status.equals(0)
              : (t.status.equals(0) & t.dateLocal.equals(today).not()),
        ))
        .get();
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
