import '../cards/models.dart';
import 'card_snapshot.dart';
import 'fsrs.dart';
import 'mix_review.dart';

class SessionStart {
  const SessionStart({
    required this.sessionId,
    required this.cardIds,
    required this.reservedReview,
    required this.reservedNew,
    required this.expiresAt,
  });

  final String sessionId;
  final List<int> cardIds;
  final int reservedReview;
  final int reservedNew;
  final DateTime expiresAt;

  int get total => cardIds.length;
}

class DailyQuota {
  const DailyQuota({
    required this.reviewCount,
    required this.newCount,
    required this.reservedReview,
    required this.reservedNew,
    required this.reviewPerDay,
    required this.newPerDay,
  });

  final int reviewCount;
  final int newCount;
  final int reservedReview;
  final int reservedNew;
  final int reviewPerDay;
  final int newPerDay;

  int get reviewRemaining => reviewPerDay - reviewCount - reservedReview;
  int get newRemaining => newPerDay - newCount - reservedNew;
}

/// 可恢复的复习会话（v3.15）。
class SessionResume {
  const SessionResume({
    required this.sessionId,
    required this.cardIds,
    required this.remaining,
    required this.total,
  });

  final String sessionId;

  /// 还没评分的卡（按原顺序）。
  final List<int> cardIds;

  /// 剩余张数（= cardIds.length，单独给是为了调用处读起来清楚）。
  final int remaining;

  /// 本轮原本的张数。
  final int total;
}

class SubmitOutcome {
  const SubmitOutcome({
    required this.result,
    required this.stateBefore,
    required this.wasNew,
  });

  final FsrsReviewResult result;
  final CardState stateBefore;
  final bool wasNew;
}

/// 混合复习的会话开始结果（v3.0.1）。
///
/// 与 SessionStart 的差别：cardIds 跨科目，所以要带上每张卡属于哪一科；
/// 预留按科目拆分，结束时才能各科一一归还。
class MixSessionStart {
  const MixSessionStart({
    required this.sessionId,
    required this.cardIds,
    required this.cardDeckIds,
    required this.deckNames,
    required this.reservedReviewByDeck,
    required this.reservedNewByDeck,
    required this.expiresAt,
  });

  final String sessionId;
  final List<int> cardIds;

  /// 与 cardIds 一一对应的科目 id（画科目胶囊、结算统计都靠它）。
  final List<int> cardDeckIds;

  /// 参与本次会话的科目 id → 名称。
  final Map<int, String> deckNames;

  final Map<int, int> reservedReviewByDeck;
  final Map<int, int> reservedNewByDeck;
  final DateTime expiresAt;

  int get total => cardIds.length;
  int get deckCount => {for (final d in cardDeckIds) d}.length;
}

/// 混合会话的中断恢复结果（v3.16）。
///
/// 与单科 [SessionResume] 的差别：混合会话跨科目，恢复时既要卡片顺序，
/// 也要每张卡属于哪一科——科目胶囊、「{科目} 已完成」提示、按科目结算都靠它。
class MixSessionResume {
  const MixSessionResume({
    required this.sessionId,
    required this.cardIds,
    required this.cardDeckIds,
    required this.deckNames,
    required this.reservedReviewByDeck,
    required this.reservedNewByDeck,
    required this.expiresAt,
    required this.remaining,
    required this.total,
  });

  final String sessionId;
  final List<int> cardIds;

  /// 与 [cardIds] 一一对应的科目 id。
  final List<int> cardDeckIds;

  final Map<int, String> deckNames;
  final Map<int, int> reservedReviewByDeck;
  final Map<int, int> reservedNewByDeck;
  final DateTime expiresAt;

  /// 还没评的张数。
  final int remaining;

  /// 本轮原本的张数（进度条分母）。
  final int total;
}

abstract interface class ReviewRepository {
  /// 取卡 + 预留，同一事务（§6.1 步骤 3）。
  ///
  /// v3.3：[`scopeIds`] 是本次可以取卡的科目集合（当前选中节点 + 其子科目，
  /// 契约 §2.13 决策 A 第 1 条「复习队列合并子科目」）。省略时只取 [deckId] 一科。
  /// 额度按 [deckId] 自己的配置算，已用/预留按整个 scope 汇总——
  /// 「今日进度按当前选中节点（含所有子节点）」。
  /// v3.8：[extraNew] 是「再学 N 张新卡」的临时加量。
  ///
  /// 只放宽**每日新卡上限**（newPerDay），**不放宽每日复习总闸**
  /// （reviewPerDay）——总闸是防止一天刷爆的那道闸，不能由一次点击绕开。
  /// 因此 reviewRemaining <= 0 时本方法仍返回 null。
  Future<SessionStart?> startSession({
    required int deckId,
    required DateTime now,
    List<int>? scopeIds,
    int extraNew = 0,
  });

  /// v3.0.1：混合复习取卡。deck_id 为 NULL 的会话即混合会话。
  ///
  /// [mixDecks] 是用户选中的科目；传空表示「所有有到期卡的科目」。
  ///
  /// v3.9：[scopeOfDeck] 用来把「父科目」展开成「父 + 其全部子科目」再取卡。
  /// 之前混合复习是按 `deck_id = ?` 精确匹配的，**子科目的卡一张都进不来**——
  /// 而单科复习从 v3.3 起就合并子科目了，两个入口的语义一直不一致
  /// （V3.3 验收里记作「混合复习与子科目叠加未验证」）。
  /// 不传时保持旧语义（每个科目各自为战），旧调用与旧测试不受影响。
  Future<MixSessionStart?> startMixedSession({
    required DateTime now,
    required MixSettings settings,
    List<int>? mixDecks,
    List<int> Function(int deckId)? scopeOfDeck,
  });

  /// 取「今天」尚未完成的**混合**会话，供中断恢复（v3.16）。
  ///
  /// 与 [resumableSession] 同一条边界：只认同一天（隔天该进新一天的复习）。
  ///
  /// 为什么混合也要恢复：混合会话每次都新开一批，而上一批的预留留在库里
  /// 要等 5 分钟租约过期才归还。用户来回进出混合复习几次，
  /// 各科 reserved_review 就按「次数 × 会话上限」累加，当天额度被吃光。
  /// 恢复同一个会话既保住了进度，也不会再堆预留。
  Future<MixSessionResume?> resumableMixedSession({required DateTime now});

  /// [scopeIds] 同 [startSession]：额度取 [deckId] 的配置，计数按 scope 汇总。
  Future<DailyQuota> quota({
    required int deckId,
    required DateTime now,
    List<int>? scopeIds,
  });

  /// 评分：计数器、卡片、日志、租约在同一事务内更新（§6.1 评分时）。
  Future<SubmitOutcome> submitReview({
    required String sessionId,
    required int cardId,
    required Grade grade,
    required DateTime at,
    required int elapsedMs,
  });

  /// 读一张卡的当前快照，供 [undoLastReview] 回滚用（v3.14）。
  Future<CardSnapshot> snapshotOf(int cardId);

  /// 取「今天这一科」尚未完成的会话，供中断恢复（v3.15）。
  ///
  /// 只认 [DateTime] 落在**同一本地日**、`status = 0`、且队列非空的会话。
  ///
  /// 为什么限定同一天：隔天回来应该直接进新一天的复习——昨天的队列今天
  /// 可能已经不 due（用户可能在别的设备复习过），硬恢复等于给出过期队列；
  /// 而且昨天的剩余额度对今天没有意义。
  ///
  /// 租约超时（5 分钟）**不影响恢复**：用户可能只是切出去接了个电话。
  /// 真正的边界是「跨天」。
  ///
  /// 返回的 cardIds 已经**剔除本轮内已评分的卡**，所以「还剩 N 张」是真实数字。
  Future<SessionResume?> resumableSession({
    required int deckId,
    required DateTime now,
    List<int>? scopeIds,
  });

  /// 撤销**刚刚**的一次评分（v3.14）。
  ///
  /// 为什么需要：复习时点错档位（该点「简单」点了「重来」）代价很大——
  /// FSRS 会把这张卡的间隔砍掉一大截，而且没有任何补救手段。
  /// 这是高频操作、误触代价高、且不可挽回，所以必须有撤销。
  ///
  /// 只允许撤销**最后一次**评分（[reviewedAt] 必须与库里最新的那条日志一致），
  /// 撤早了或撤错了都会拒绝，避免把历史记录改乱。
  ///
  /// [snapshot] 是评分**前**读出的整行快照（见 [CardSnapshot] 说明为什么必须存），
  /// [siblingCardIds] 是评分时被自动埋藏的同笔记兄弟卡，撤销要把它们的
  /// `buried_until` 一并清掉。
  Future<int> undoLastReview({
    required String sessionId,
    required int cardId,
    required DateTime reviewedAt,
    required CardSnapshot snapshot,
    required List<int> siblingCardIds,
  });

  /// 正常结束会话：按 session 剩余预留归还，幂等。
  Future<void> finishSession({required String sessionId, required DateTime now});

  /// 租约超时扫描：归还预留并置 expired，幂等。
  Future<int> expireStaleSessions({required DateTime now});

  /// 心跳续约。
  Future<void> renewLease({required String sessionId, required DateTime now});

  /// §10.1：恢复前置——无论是否超时，归还所有本地 active 会话的预留。
  ///
  /// [forceAll] = true 时**连今天的也算**。
  ///
  /// 为什么恢复/同步要强制全关：这两个场景会用备份里的计数器整表覆盖
  /// 本地账本，本地任何尚未归还的预留都会被覆盖掉——留着一个「活跃」
  /// 会话却对应不上账本，之后归还时会把别人的额度减成负数。
  ///
  /// 而启动清理（`[forceAll] = false`）只关**不是今天**的：今天的会话
  /// 要留着供中断恢复（v3.15）。
  Future<int> closeAllActiveSessions({
    required DateTime now,
    bool forceAll = false,
  });
}
