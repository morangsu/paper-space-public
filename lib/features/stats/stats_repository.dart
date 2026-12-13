import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/format.dart';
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
class DeckDue {
  const DeckDue({
    required this.deckId,
    required this.name,
    required this.count,
  });

  final int deckId;
  final String name;
  final int count;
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
  Future<StatsSnapshot> load({int? deckId, required DateTime now});

  /// 各科目「今天到期」的数量，按从多到少排序（统计第 6 块）。
  Future<List<DeckDue>> dueByDeck({required DateTime now});
}

class DriftStatsRepository implements StatsRepository {
  DriftStatsRepository(this._db);

  final AppDatabase _db;

  @override
  Future<StatsSnapshot> load({int? deckId, required DateTime now}) async {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final todayKey = localDateKey(today);
    final deckFilter = deckId == null ? '' : ' AND deck_id = ?';
    final deckVars = deckId == null
        ? const <Variable<Object>>[]
        : [Variable.withInt(deckId)];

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

    final logJoin = deckId == null ? '' : 'JOIN cards c2 ON c2.id = l.card_id';
    final logDeckFilter = deckId == null ? '' : ' AND c2.deck_id = ?';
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

    final startMs = today.toUtc().millisecondsSinceEpoch;
    final endMs = today
        .add(const Duration(days: 7))
        .toUtc()
        .millisecondsSinceEpoch;
    final dueRows = await _db
        .customSelect(
          "SELECT CAST(strftime('%Y-%m-%d', due / 1000, 'unixepoch', 'localtime') AS TEXT) AS d, "
          'COUNT(*) AS cnt FROM cards '
          'WHERE deleted_at IS NULL AND suspended = 0 '
          'AND (buried_until IS NULL OR buried_until <= ?) AND due >= ? AND due < ?$deckFilter '
          'GROUP BY d',
          variables: [
            Variable.withInt(startMs),
            Variable.withInt(startMs),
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
    final rows = await _db
        .customSelect(
          'SELECT d.id AS deck_id, d.name AS name, COUNT(c.id) AS cnt '
          'FROM decks d LEFT JOIN cards c ON c.deck_id = d.id '
          'AND c.deleted_at IS NULL AND c.suspended = 0 '
          'AND (c.buried_until IS NULL OR c.buried_until <= ?) AND c.due < ? '
          'WHERE d.deleted_at IS NULL '
          'GROUP BY d.id, d.name ORDER BY cnt DESC, d.name ASC',
          variables: [
            Variable.withInt(today.toUtc().millisecondsSinceEpoch),
            Variable.withInt(endMs),
          ],
          readsFrom: {_db.decks, _db.cards},
        )
        .get();
    return [
      for (final row in rows)
        DeckDue(
          deckId: row.read<int>('deck_id'),
          name: row.read<String>('name'),
          count: row.read<int>('cnt'),
        ),
    ];
  }
}
