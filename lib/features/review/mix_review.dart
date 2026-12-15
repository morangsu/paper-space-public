import 'dart:math' as math;

import 'queue.dart';

/// 混合复习的配额计算方式（v3.0.1 契约 §2.6）。
///
/// 四种模式全给用户自选：「一天能做多少张」没有唯一正确答案，
/// 想压总量的人要 B，想把每科额度用干净的人要 A。
enum MixQuotaMode {
  sum('sum', 'A 求和', '各科剩余额度之和'),
  independent('independent', 'B 独立上限', '单独设上限，不占用各科额度'),
  unlimited('unlimited', 'C 不限', '只看今天到期多少'),
  proportional('proportional', 'D 按比例', '各科按剩余额度比例分配总数');

  const MixQuotaMode(this.wire, this.label, this.hint);

  final String wire;
  final String label;
  final String hint;

  static MixQuotaMode fromWire(String? wire) =>
      values.firstWhere((m) => m.wire == wire, orElse: () => MixQuotaMode.sum);
}

/// 混合复习的用户设置（存 app_settings，不新增表）。
class MixSettings {
  const MixSettings({
    this.mode = MixQuotaMode.independent,
    this.dailyLimit = 50,
  });

  /// 默认 B（契约：默认推荐独立上限），默认上限 50。
  static const defaults = MixSettings();

  final MixQuotaMode mode;
  final int dailyLimit;

  MixSettings copyWith({MixQuotaMode? mode, int? dailyLimit}) => MixSettings(
    mode: mode ?? this.mode,
    dailyLimit: dailyLimit ?? this.dailyLimit,
  );
}

/// 一个科目在混合队列里的候选池。
class MixDeckPool {
  const MixDeckPool({
    required this.deckId,
    required this.dueCards,
    required this.newCards,
    required this.reviewRemaining,
    required this.newRemaining,
    required this.sessionCap,
  });

  final int deckId;
  final List<QueueCandidate> dueCards;
  final List<QueueCandidate> newCards;

  /// 该科今日还能复习多少张（reviewPerDay − review_count − reserved_review）。
  final int reviewRemaining;
  final int newRemaining;
  final int sessionCap;
}

/// 混合队列的取卡结果。
class MixQueuePlan {
  const MixQueuePlan({
    required this.cardIds,
    required this.cardDeckIds,
    required this.reviewReservedByDeck,
    required this.newReservedByDeck,
    required this.countersReserved,
  });

  /// 全局按 due 升序排好的卡；不含科目轮转。
  final List<int> cardIds;

  /// 与 cardIds 一一对应的科目 id（会话页画科目胶囊、结算统计都要用）。
  final List<int> cardDeckIds;

  /// 各科被预留的复习名额。模式 B 下全为 0（不占用单科额度）。
  final Map<int, int> reviewReservedByDeck;

  /// 各科被预留的新卡名额。
  final Map<int, int> newReservedByDeck;

  /// 这些预留**有没有真的写进 daily_counters**。
  ///
  /// 模式 B 是 false：账本上记着「某科借了几张」（结束时要知道还多少），
  /// 但没往该科的计数器加，所以归还时也不能去减。
  /// 少了这个标记，要么账本丢账（额度挂死），要么减出负数（额度虚高）。
  final bool countersReserved;

  int get total => cardIds.length;
  bool get isEmpty => cardIds.isEmpty;
  int get reviewTotal => reviewReservedByDeck.values.fold(0, (a, b) => a + b);
  int get newTotal => newReservedByDeck.values.fold(0, (a, b) => a + b);
  int get deckCount => {for (final d in cardDeckIds) d}.length;
}

/// 混合取卡：每科先按自己的额度算出候选，再**全局按 due 升序**合并，最后按模式截断。
///
/// 与单科 planQueue 的关系：单科先取满到期旧卡再取新卡，混合照办；
/// 但排序在合并之后做——否则就成了「科目轮转」，而契约要的是全局 due 升序。
///
/// 排序键：(due, cardId)。加 cardId 是为了结果稳定可测，
/// 否则同一毫秒到期的两张卡顺序取决于 Map 迭代，测试会飘。
MixQueuePlan planMixedQueue({
  required MixSettings settings,
  required List<MixDeckPool> decks,
}) {
  if (decks.isEmpty) {
    return const MixQueuePlan(
      cardIds: [],
      cardDeckIds: [],
      reviewReservedByDeck: {},
      newReservedByDeck: {},
      countersReserved: false,
    );
  }

  // B 与 C 都不该被「该科今日还剩多少」卡住：
  //   B 是「单独上限、不占各科额度」，自然不能按各科额度截断；
  //   C 是「只看今天到期多少」。
  // 两者仍受各科 sessionCap 约束（契约 §2.4：还受各科 sessionCap 的总和约束）。
  // D 也要放宽：它的语义是「把总数按各科剩余额度的比例分下去」，
  // 若先按各科自己的剩余额度截断，每科就只能拿到自己那份，
  // 结果与 A 完全相同——那就白设了一个模式。
  // 例：科目 1 剩 10 但只有 2 张卡、科目 2 剩 2 却有 20 张卡。
  //     A 得 2+2=4 张；D 的总数是 12，科目 1 吃不下 10 张，余量回流给科目 2，得 12 张。
  final ignoreDeckQuota =
      settings.mode == MixQuotaMode.independent ||
      settings.mode == MixQuotaMode.unlimited ||
      settings.mode == MixQuotaMode.proportional;

  // 每科各自的候选（已按该科规则截断），并保留「属于哪一科」。
  final perDeck = <int, List<_Candidate>>{};
  for (final deck in decks) {
    final plan = planQueue(
      reviewRemaining: ignoreDeckQuota ? deck.sessionCap : deck.reviewRemaining,
      newRemaining: deck.newRemaining,
      sessionCap: deck.sessionCap,
      dueCards: deck.dueCards,
      newCards: deck.newCards,
    );
    final dueById = {for (final c in deck.dueCards) c.cardId: c.due};
    final newById = {for (final c in deck.newCards) c.cardId: c.due};
    final list = <_Candidate>[
      for (final id in plan.dueCardIds)
        _Candidate(
          cardId: id,
          due: dueById[id] ?? _epoch,
          deckId: deck.deckId,
          isNew: false,
        ),
      for (final id in plan.newCardIds)
        _Candidate(
          cardId: id,
          due: newById[id] ?? _epoch,
          deckId: deck.deckId,
          isNew: true,
        ),
    ];
    if (list.isNotEmpty) perDeck[deck.deckId] = list;
  }

  // 各科按 due 排好，供后续「按科目取前 N 张」使用。
  for (final list in perDeck.values) {
    list.sort(_byDueThenId);
  }

  final all = [for (final list in perDeck.values) ...list]..sort(_byDueThenId);

  final taken = switch (settings.mode) {
    // A：各科候选之和（每科已被自己的剩余额度截断，求和是自然结果）。
    MixQuotaMode.sum || MixQuotaMode.unlimited => all,

    // B：总量由独立上限兜住。
    MixQuotaMode.independent => _takeByLimit(all, settings.dailyLimit),

    // D：总量 = min(各科剩余之和, 实际候选数)，再按剩余额度比例分给各科。
    MixQuotaMode.proportional => _takeProportional(
      all: all,
      perDeck: perDeck,
      remainingByDeck: {
        for (final d in decks) d.deckId: math.max(0, d.reviewRemaining),
      },
    ),
  };

  final reviewReserved = <int, int>{};
  final newReserved = <int, int>{};
  for (final e in taken) {
    if (e.isNew) {
      newReserved[e.deckId] = (newReserved[e.deckId] ?? 0) + 1;
    } else {
      reviewReserved[e.deckId] = (reviewReserved[e.deckId] ?? 0) + 1;
    }
  }

  // 模式 B 不占用单科额度：预留记 0。
  // 但 review_count 会照常累加（见 review_repository_impl），
  // 否则总览「今日复习」在做完混合复习后不动，统计口径就变了——
  // 而契约要求统计完全不变。
  // 预留数必须**如实记录**，不能因为「模式 B 不占额度」就清成 0。
  //
  // 第一版写成了「B 模式 → 全部记 0」，结果 reserved_by_deck 变成 {"1":{"r":0,"n":0}}，
  // 结束时无从知道该给哪一科还多少，那几科的 reserved_review 就永久挂着
  // （真机实测：会话结束后 deck 1 的 reserved_review 卡在 5）。
  //
  // 正确做法：**永远记实际借了多少**；「B 不占各科额度」体现在
  //   - 取卡时不受各科 reviewRemaining 限制（见 ignoreDeckQuota）
  //   - 加预留时不写 daily_counters（见 startMixedSession 的 skip）
  // 而不是把账本清零。
  final reservedReview = reviewReserved;
  final reservedNew = newReserved;

  return MixQueuePlan(
    cardIds: [for (final e in taken) e.cardId],
    cardDeckIds: [for (final e in taken) e.deckId],
    reviewReservedByDeck: reservedReview,
    newReservedByDeck: reservedNew,
    // 只有模式 B 不写计数器；其余三种都按科目加、结束时按科目还。
    countersReserved: settings.mode != MixQuotaMode.independent,
  );
}

final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

int _byDueThenId(_Candidate a, _Candidate b) {
  final byDue = a.due.compareTo(b.due);
  return byDue != 0 ? byDue : a.cardId.compareTo(b.cardId);
}

/// B：取前 limit 张。limit <= 0 视为「不限」——
/// 用户把数字清空时不该变成「一张都不给」。
List<_Candidate> _takeByLimit(List<_Candidate> all, int limit) {
  if (limit <= 0 || limit >= all.length) return all;
  return all.take(limit).toList();
}

/// D：总量 = min(各科剩余额度之和, 候选数)，按各科剩余额度**比例**分配。
///
/// 用 D'Hondt（最高均数）逐个分配名额：每一轮把名额给
/// `剩余额度 / (已分名额 + 1)` 最大的科目，且该科还有卡。
///
/// 为什么不用「先按比例取整、再补余量」：那种写法在「某科额度富余但没卡」时
/// 会先给它超过库存的配额，多出来的名额直接蒸发，余量根本回流不到别的科目
/// （实测：科目 1 剩 10 额度只有 2 张卡、科目 2 剩 2 有 20 张卡，
///  正确结果 2+10=12，取整法只给出 2+3=5）。
/// D'Hondt 每轮都重新比较，科目 1 一取满就被排除，余量自然流向科目 2。
///
/// 平局按 deckId 升序，保证结果确定可测。
List<_Candidate> _takeProportional({
  required List<_Candidate> all,
  required Map<int, List<_Candidate>> perDeck,
  required Map<int, int> remainingByDeck,
}) {
  final totalRemaining = remainingByDeck.values.fold(0, (a, b) => a + b);
  final target = totalRemaining <= 0
      ? all.length
      : math.min(totalRemaining, all.length);
  if (target >= all.length) return all;
  if (target <= 0) return const [];

  // 只有「有剩余额度且有卡」的科目参与分配。
  final active = [
    for (final entry in perDeck.entries)
      if ((remainingByDeck[entry.key] ?? 0) > 0) entry.key,
  ]..sort();
  if (active.isEmpty) return all.take(target).toList();

  final quota = {for (final id in active) id: 0};
  var seats = 0;
  while (seats < target) {
    int? best;
    var bestScore = -1.0;
    for (final id in active) {
      final got = quota[id]!;
      if (got >= perDeck[id]!.length) continue; // 这科没卡了
      final score = (remainingByDeck[id] ?? 0) / (got + 1);
      // 平局取 deckId 小的：active 已升序，这里用严格大于即可。
      if (score > bestScore) {
        bestScore = score;
        best = id;
      }
    }
    if (best == null) break; // 所有科目都取尽了
    quota[best] = quota[best]! + 1;
    seats++;
  }

  final picked = <_Candidate>[];
  for (final id in active) {
    picked.addAll(perDeck[id]!.take(quota[id]!));
  }
  picked.sort(_byDueThenId);
  return picked;
}

class _Candidate {
  const _Candidate({
    required this.cardId,
    required this.due,
    required this.deckId,
    required this.isNew,
  });

  final int cardId;
  final DateTime due;
  final int deckId;
  final bool isNew;
}
