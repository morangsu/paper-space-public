import 'package:drift/drift.dart' show Value;

import '../../core/db/database.dart';

/// 一张卡在**评分前**的完整快照（v3.14 撤销用）。
///
/// ## 为什么必须有这个类型
///
/// `review_logs` 只存 `stability_after` / `difficulty_after`，
/// **不存评分前的值**。所以一次 `submitReview` 之后，卡片原来的
/// stability/difficulty 就永久丢失了——事后想精确撤销，数据已经不存在。
///
/// 第一版撤销尝试「恢复成上一条日志的值」，那是错的：
/// 中间如果经历过 learning 步骤，或者上一条日志根本不存在（新卡首评），
/// 恢复出来的就不是评分前那个状态，等于把卡片推进一个**从未存在过的状态**。
///
/// 所以改成：评分前由调用方把整行读出来存成快照，撤销时按快照逐字段写回。
/// 多存一个对象的成本，换的是「撤销后数据与评分前**逐字节相同**」。
class CardSnapshot {
  const CardSnapshot({
    required this.state,
    required this.stepIdx,
    required this.stability,
    required this.difficulty,
    required this.fsrsVersion,
    required this.due,
    required this.lastReview,
    required this.reps,
    required this.lapses,
    required this.suspended,
    required this.buriedUntil,
    required this.leech,
  });

  final int state;
  final int stepIdx;
  final double stability;
  final double difficulty;
  final String? fsrsVersion;
  final int due;
  final int? lastReview;
  final int reps;
  final int lapses;
  final int suspended;
  final int? buriedUntil;
  final int leech;

  /// 从库里的行读出快照。
  factory CardSnapshot.fromRow(CardRow row) => CardSnapshot(
    state: row.state,
    stepIdx: row.stepIdx,
    stability: row.stability,
    difficulty: row.difficulty,
    fsrsVersion: row.fsrsVersion,
    due: row.due,
    lastReview: row.lastReview,
    reps: row.reps,
    lapses: row.lapses,
    suspended: row.suspended,
    buriedUntil: row.buriedUntil,
    leech: row.leech,
  );

  /// 写回用的 companion。注意 null 也要显式写回（`Value(x)` 而不是 absent），
  /// 否则「评分前 last_review 是 null」这种情况恢复不出来。
  CardsCompanion toCompanion() => CardsCompanion(
    state: Value(state),
    stepIdx: Value(stepIdx),
    stability: Value(stability),
    difficulty: Value(difficulty),
    fsrsVersion: Value(fsrsVersion),
    due: Value(due),
    lastReview: Value(lastReview),
    reps: Value(reps),
    lapses: Value(lapses),
    suspended: Value(suspended),
    buriedUntil: Value(buriedUntil),
    leech: Value(leech),
  );
}
