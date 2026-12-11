import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../review/fsrs.dart';
import 'models.dart';

/// 单张卡的复习历史（只读，附录 D）。数据源 review_logs；归档孤儿日志（card_id 为 NULL）无法关联，不在此列。
class CardHistoryEntry {
  const CardHistoryEntry({
    required this.id,
    required this.reviewedAt,
    required this.grade,
    required this.stateBefore,
    required this.stateAfter,
    required this.elapsedMs,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.stabilityAfter,
    required this.difficultyAfter,
  });

  final int id;
  final DateTime reviewedAt;
  final Grade grade;
  final CardState stateBefore;
  final CardState stateAfter;
  final int elapsedMs;
  final double elapsedDays;
  final double? scheduledDays;
  final double stabilityAfter;
  final double difficultyAfter;
}

class CardHistory {
  const CardHistory({
    required this.card,
    required this.entries,
    required this.total,
    required this.againCount,
    required this.truncated,
  });

  final CardItem card;

  /// 倒序（最近在上），最多 200 条。
  final List<CardHistoryEntry> entries;

  /// 全部日志条数（不截断）。
  final int total;
  final int againCount;
  final bool truncated;

  bool get isEmpty => total == 0;

  /// 遗忘率 = Again 占比；没有日志时为 null。
  double? get lapseRate => total == 0 ? null : againCount / total;
}

abstract interface class CardHistoryRepository {
  /// 卡片不存在或已删除时返回 null。
  Future<CardHistory?> load(int cardId);
}

class DriftCardHistoryRepository implements CardHistoryRepository {
  DriftCardHistoryRepository(this._db, this._cards);

  static const int maxEntries = 200;

  final AppDatabase _db;
  final CardRepository _cards;

  @override
  Future<CardHistory?> load(int cardId) async {
    final card = await _cards.findCard(cardId);
    if (card == null) return null;

    final rows = await _db.customSelect(
      'SELECT * FROM review_logs WHERE card_id = ? ORDER BY reviewed_at DESC, id DESC LIMIT ?',
      variables: [Variable.withInt(cardId), Variable.withInt(maxEntries + 1)],
      readsFrom: {_db.reviewLogs},
    ).get();
    final truncated = rows.length > maxEntries;
    final entries = <CardHistoryEntry>[
      for (final row in rows.take(maxEntries))
        CardHistoryEntry(
          id: row.read<int>('id'),
          reviewedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('reviewed_at'), isUtc: true),
          grade: Grade.fromValue(row.read<int>('grade')),
          stateBefore: CardState.fromValue(row.read<int>('state_before')),
          stateAfter: CardState.fromValue(row.read<int>('state_after')),
          elapsedMs: row.read<int>('elapsed_ms'),
          elapsedDays: row.read<double>('elapsed_days'),
          scheduledDays: row.read<double?>('scheduled_days'),
          stabilityAfter: row.read<double>('stability_after'),
          difficultyAfter: row.read<double>('difficulty_after'),
        ),
    ];

    final agg = await _db.customSelect(
      'SELECT COUNT(*) AS c, COALESCE(SUM(grade = 1), 0) AS a FROM review_logs WHERE card_id = ?',
      variables: [Variable.withInt(cardId)],
      readsFrom: {_db.reviewLogs},
    ).get();
    final total = agg.first.read<int>('c');
    final againCount = agg.first.read<int>('a');

    return CardHistory(
      card: card,
      entries: entries,
      total: total,
      againCount: againCount,
      truncated: truncated,
    );
  }
}