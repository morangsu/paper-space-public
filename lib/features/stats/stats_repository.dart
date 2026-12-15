import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/format.dart';
import '../decks/deck_tree.dart';
import '../decks/models.dart';

/// 统计聚合（附录 C）。口径与 §5.9 一致：默认看「当前科目」，
/// 页面上可切到「全部科目」；切到全部时限额不可加总，UI 显示「—」。
class DayStat {
  const DayStat({
    required this.localDate,
    required this.again,
    required this.hard,
    required this.good,
    required this.easy,
  });

  final DateTime localDate;
  final int again;
  final int hard;
  final int good;
  final int easy;

  int get total => again + hard + good + easy;

  int get passed => total - again;
}

class DayDue {
  const DayDue({required this.localDate, required this.count});

  final DateTime localDate;
  final int count;
}

/// 各科待复习（统计第 6 块 / 总览待办）。
///
/// v3.3 契约 §2.14：**按父级聚合**，[children] 是展开后要看的子级明细。
/// 父科目的 [count] 是父 + 全部子科目的合计（不是父自己那一科）。
class DeckDue {
  const DeckDue({
    required this.deckId,
    required this.name,
    required this.count,
    this.children = const [],
  });

  final int deckId;
  final String name;
  final int count;

  /// 父行的子级明细；子行恒为空。
  final List<DeckDue> children;

  bool get hasChildren => children.isNotEmpty;

  /// 父级那行摊平成「父自己 + 各子」：父自己那一科的数 = 合计 − 子级之和。
  ///
  /// 父自己那行带「（本科）」后缀、且为 0 时不列：
  /// 否则展开后会出现「日语 N2 3」紧跟着一条同名的「日语 N2 3」——
  /// 真机上看着像重复渲染，实际是合计和本科两行同值。
  List<DeckDue> get flatChildren {
    final own = count - children.fold<int>(0, (sum, c) => sum + c.count);
    return [
      if (own > 0)
        DeckDue(deckId: deckId, name: '$name（本级）', count: own),
      ...children,
    ];
  }
}

class StatsSnapshot {
  const StatsSnapshot({
    required this.label,
    required this.newLimit,
    required this.reviewLimit,
    required this.todayNew,
    required this.todayReview,
    required this.streak,
    required this.total,
    required this.newCards,
    required this.learning,
    required this.reviewCards,
    required this.relearning,
    required this.days,
    required this.dueNext7,
    required this.heatDays,
  });

  /// 「全部科目」或科目名。
  final String label;

  /// 全部科目模式下为 null（限额不能简单相加）。
  final int? newLimit;
  final int? reviewLimit;

  final int todayNew;
  final int todayReview;
  final int streak;

  final int total;
  final int newCards;
  final int learning;
  final int reviewCards;
  final int relearning;

  /// 近 30 天，按日期升序、固定 30 条（无复习的日子补 0）。
  final List<DayStat> days;

  /// 今天起未来 7 天（含今天），固定 7 条。
  final List<DayDue> dueNext7;

  /// 热力图用：7 列（周一起）× 5 行 = 35 格，按行铺开；
  /// 两端不足一个整周的位置是 null（画成空格子）。
  final List<DayStat?> heatDays;

  int get reviewTotal30 => days.fold(0, (sum, d) => sum + d.total);

  int get reviewAgain30 => days.fold(0, (sum, d) => sum + d.again);

  /// 30 天记忆率 = 1 − Again 占比；没有复习记录时为 null。
  double? get retention30 {
    final total = reviewTotal30;
    if (total == 0) return null;
    return 1 - reviewAgain30 / total;
  }
}

abstract interface class StatsRepository {
  /// [deckId] 为 null 表示全部科目。
  ///
  /// v3.3：[scopeIds] 是取数范围（当前节点 + 其子科目，契约 §2.14
  /// 「选父科目显示其下所有卡」）。给了它就用它，不再只看 [deckId] 一科；
  /// 省略时退回单科语义。[deckId] 仍决定标题与限额显示。
  Future<StatsSnapshot> load({
    int? deckId,
    required DateTime now,
    List<int>? scopeIds,
  });

  /// 各科目「今天到期」的数量，按从多到少排序（统计第 6 块）。
  ///
  /// v3.3：返回的是**树**——父级一行（含子级合计）带 children。
  Future<List<DeckDue>> dueByDeck({required DateTime now});
}

class DriftStatsRepository implements StatsRepository {
  DriftStatsRepository(this._db);

  final AppDatabase _db;

  @override
  Future<StatsSnapshot> load({
    int? deckId,
    required DateTime now,
    List<int>? scopeIds,
  }) async {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final todayKey = localDateKey(today);
    // v3.3：范围是「当前节点 + 其子科目」的集合，不是单个 deck_id。
    // 全部科目（deckId == null 且没给 scopeIds）时仍然不加过滤。
    final scope = _resolveScope(deckId: deckId, scopeIds: scopeIds);
    final deckFilter = scope == null
        ? ''
        : ' AND deck_id IN ${deckScopePlaceholders(scope)}';
    final deckVars = <Variable<Object>>[
      for (final id in scope ?? const <int>[]) Variable.withInt(id),
    ];

    DeckRow? deck;
    DeckConfig? config;
    if (deckId != null) {
      final rows = await (_db.select(
        _db.decks,
      )..where((t) => t.id.equals(deckId))).get();
      if (rows.isNotEmpty) {
        deck = rows.first;
        config = DeckConfig.parse(deck.configJson).config;
      }
    }

    final counters = await _db
        .customSelect(
          'SELECT COALESCE(SUM(new_count), 0) AS n, COALESCE(SUM(review_count), 0) AS r '
          'FROM daily_counters WHERE date_local = ?$deckFilter',
          variables: [Variable.withString(todayKey), ...deckVars],
          readsFrom: {_db.dailyCounters},
        )
        .get();
    final todayNew = counters.first.read<int>('n');
    final todayReview = counters.first.read<int>('r');

    final states = await _db
        .customSelect(
          'SELECT state, COUNT(*) AS cnt FROM cards '
          'WHERE deleted_at IS NULL AND suspended = 0$deckFilter GROUP BY state',
          variables: deckVars,
          readsFrom: {_db.cards},
        )
        .get();
    var newCards = 0;
    var learning = 0;
    var reviewCards = 0;
    var relearning = 0;
    for (final row in states) {
      final count = row.read<int>('cnt');
      switch (row.read<int>('state')) {
        case 0:
          newCards += count;
        case 1:
          learning += count;
        case 2:
          reviewCards += count;
        case 3:
          relearning += count;
      }
    }
    final total = newCards + learning + reviewCards + relearning;

    // 范围是集合（父 + 子科目），占位符必须跟 deckVars 数量一致：
    // 写成单数的 `c2.deck_id = ?` 而传两个变量会直接报参数个数不符——
    // 真机上就是这里让总览一直转圈（统计页拉不起来）。
    final logJoin = deckFilter.isEmpty ? '' : 'JOIN cards c2 ON c2.id = l.card_id';
    final logDeckFilter = deckFilter.isEmpty
        ? ''
        : ' AND c2.deck_id IN ${deckScopePlaceholders(scope!)}';
    final fromKey = localDateKey(today.subtract(const Duration(days: 29)));

    final logRows = await _db
        .customSelect(
          'SELECT l.reviewed_local_date AS d, l.grade AS g, COUNT(*) AS cnt '
          'FROM review_logs l $logJoin '
          'WHERE l.reviewed_local_date >= ? AND l.reviewed_local_date <= ?$logDeckFilter '
          'GROUP BY d, g',
          variables: [
            Variable.withString(fromKey),
            Variable.withString(todayKey),
            ...deckVars,
          ],
          readsFrom: {_db.reviewLogs},
        )
        .get();

    final byDay = <String, List<int>>{};
    for (final row in logRows) {
      final key = row.read<String>('d');
      final grade = row.read<int>('g');
      final bucket = byDay.putIfAbsent(key, () => [0, 0, 0, 0]);
      if (grade >= 1 && grade <= 4) bucket[grade - 1] += row.read<int>('cnt');
    }
    final days = <DayStat>[];
    for (var i = 29; i >= 0; i--) {
      final date = today.subtract(Duration(days: i));
      final bucket = byDay[localDateKey(date)] ?? const [0, 0, 0, 0];
      days.add(
        DayStat(
          localDate: date,
          again: bucket[0],
          hard: bucket[1],
          good: bucket[2],
          easy: bucket[3],
        ),
      );
    }

    // 连续天数：从今天往回数；今天还没复习就从昨天起算，避免早上打开时显示 0。
    final streakRows = await _db
        .customSelect(
          'SELECT DISTINCT l.reviewed_local_date AS d FROM review_logs l $logJoin '
          'WHERE l.reviewed_local_date <= ?$logDeckFilter ORDER BY d DESC LIMIT 400',
          variables: [Variable.withString(todayKey), ...deckVars],
          readsFrom: {_db.reviewLogs},
        )
        .get();
    final activeDays = <DateTime>{
      for (final row in streakRows) ?DateTime.tryParse(row.read<String>('d')),
    };
    var streak = 0;
    var cursor = today;
    if (!activeDays.contains(cursor)) {
      cursor = today.subtract(const Duration(days: 1));
    }
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // 「今天到期」要把**昨天及更早的逾期卡**一起算进来：
    // 卡库、复习队列、混合入口、提醒服务都是 `due <= now`，如果这里只从
    // 今天 0 点起算（`due >= 今天0点`），隔天回来时会看到「今天到期 0 /
    // 没有到期卡片」，而卡库却显示几千张——真机平板实测踩到过。
    //
    // 做法：拿 today 0 点到 today+7 0 点的所有到期卡，到期日早于今天的
    // 折叠进今天那一格（dueNext7[0]）；未来 6 天仍按自然日分组。
    // buried_until 用当前时刻判断（不是今天 0 点），埋到今晚的卡今天仍不出现。
    final startMs = today.toUtc().millisecondsSinceEpoch;
    final endMs = today
        .add(const Duration(days: 7))
        .toUtc()
        .millisecondsSinceEpoch;
    final nowMs = now.toUtc().millisecondsSinceEpoch;
    final dueRows = await _db
        .customSelect(
          "SELECT CASE WHEN due < ? THEN ? "
          "ELSE CAST(strftime('%Y-%m-%d', due / 1000, 'unixepoch', 'localtime') AS TEXT) END AS d, "
          'COUNT(*) AS cnt FROM cards '
          'WHERE deleted_at IS NULL AND suspended = 0 '
          'AND (buried_until IS NULL OR buried_until <= ?) AND due < ?$deckFilter '
          'GROUP BY d',
          variables: [
            Variable.withInt(startMs),
            Variable.withString(todayKey),
            Variable.withInt(nowMs),
            Variable.withInt(endMs),
            ...deckVars,
          ],
          readsFrom: {_db.cards},
        )
        .get();
    final dueByDay = {
      for (final row in dueRows) row.read<String>('d'): row.read<int>('cnt'),
    };
    final dueNext7 = <DayDue>[
      for (var i = 0; i < 7; i++)
        DayDue(
          localDate: today.add(Duration(days: i)),
          count: dueByDay[localDateKey(today.add(Duration(days: i)))] ?? 0,
        ),
    ];

    // 热力图固定 7 列（周一起）× 5 行 = 35 格。
    // 今天固定在「最后一行、今天所在星期的那一列」：index = 28 + (weekday - 1)，
    // 之前的日期按天往前排，落不进网格的（今天在周一时的最早 1 天）与未来格子都是 null。
    final todayIndex = 28 + (today.weekday - 1);
    final heatDays = List<DayStat?>.filled(35, null);
    for (var i = 0; i < days.length; i++) {
      final index = todayIndex - (days.length - 1 - i);
      if (index >= 0 && index < 35) heatDays[index] = days[i];
    }

    return StatsSnapshot(
      label: deck?.name ?? '全部科目',
      newLimit: deckId == null ? null : config?.newPerDay,
      reviewLimit: deckId == null ? null : config?.reviewPerDay,
      todayNew: todayNew,
      todayReview: todayReview,
      streak: streak,
      total: total,
      newCards: newCards,
      learning: learning,
      reviewCards: reviewCards,
      relearning: relearning,
      days: days,
      dueNext7: dueNext7,
      heatDays: heatDays,
    );
  }

  @override
  Future<List<DeckDue>> dueByDeck({required DateTime now}) async {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final endMs = today
        .add(const Duration(days: 1))
        .toUtc()
        .millisecondsSinceEpoch;

    final deckRows = await _db
        .customSelect(
          'SELECT id, name, parent_id FROM decks WHERE deleted_at IS NULL',
          readsFrom: {_db.decks},
        )
        .get();
    final counts = await _db
        .customSelect(
          'SELECT c.deck_id AS deck_id, COUNT(c.id) AS cnt '
          'FROM cards c JOIN decks d ON d.id = c.deck_id '
          'AND d.deleted_at IS NULL '
          'WHERE c.deleted_at IS NULL AND c.suspended = 0 '
          'AND (c.buried_until IS NULL OR c.buried_until <= ?) AND c.due < ? '
          'GROUP BY c.deck_id',
          variables: [
            Variable.withInt(today.toUtc().millisecondsSinceEpoch),
            Variable.withInt(endMs),
          ],
          readsFrom: {_db.decks, _db.cards},
        )
        .get();
    final byDeck = <int, int>{
      for (final row in counts) row.read<int>('deck_id'): row.read<int>('cnt'),
    };

    // 按父级聚合（契约 §2.14）：父行 = 父自己 + 全部子级；子行挂在下面。
    // 子科目的父若已被删/不在表里，它自己当根出现，不会凭空消失。
    final ids = <int>{for (final row in deckRows) row.read<int>('id')};
    final childrenOf = <int, List<QueryRow>>{};
    final roots = <QueryRow>[];
    for (final row in deckRows) {
      final parentId = row.read<int?>('parent_id');
      if (parentId == null || !ids.contains(parentId) || parentId == row.read<int>('id')) {
        roots.add(row);
      } else {
        (childrenOf[parentId] ??= <QueryRow>[]).add(row);
      }
    }

    DeckDue due(QueryRow row) => DeckDue(
      deckId: row.read<int>('id'),
      name: row.read<String>('name'),
      count: byDeck[row.read<int>('id')] ?? 0,
    );

    final out = <DeckDue>[];
    for (final root in roots) {
      final self = due(root);
      final kids = [
        for (final child in childrenOf[root.read<int>('id')] ?? const <QueryRow>[])
          due(child),
      ]..sort((a, b) => b.count.compareTo(a.count));
      // 没有子级时不要包一层空 children：界面上就没得展开。
      if (kids.isEmpty) {
        out.add(self);
      } else {
        out.add(
          DeckDue(
            deckId: self.deckId,
            name: self.name,
            count: self.count + kids.fold(0, (sum, c) => sum + c.count),
            children: kids,
          ),
        );
      }
    }
    // 父级按合计从多到少；同分时名字升序，顺序稳定可测。
    out.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });
    return out;
  }

  /// 取数范围：显式 [scopeIds] 优先（它已含当前节点）；
  /// 没给时退回「只有 [deckId] 这一科」；[deckId] 也为 null 时返回 null = 全部科目。
  List<int>? _resolveScope({int? deckId, List<int>? scopeIds}) {
    if (scopeIds != null && scopeIds.isNotEmpty) return scopeIds;
    return deckId == null ? null : [deckId];
  }
}
