import '../cards/models.dart';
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

abstract interface class ReviewRepository {
  /// 取卡 + 预留，同一事务（§6.1 步骤 3）。
  Future<SessionStart?> startSession({required int deckId, required DateTime now});

  /// v3.0.1：混合复习取卡。deck_id 为 NULL 的会话即混合会话。
  ///
  /// [mixDecks] 是用户选中的科目；传空表示「所有有到期卡的科目」。
  Future<MixSessionStart?> startMixedSession({
    required DateTime now,
    required MixSettings settings,
    List<int>? mixDecks,
  });

  Future<DailyQuota> quota({required int deckId, required DateTime now});

  /// 评分：计数器、卡片、日志、租约在同一事务内更新（§6.1 评分时）。
  Future<SubmitOutcome> submitReview({
    required String sessionId,
    required int cardId,
    required Grade grade,
    required DateTime at,
    required int elapsedMs,
  });

  /// 正常结束会话：按 session 剩余预留归还，幂等。
  Future<void> finishSession({required String sessionId, required DateTime now});

  /// 租约超时扫描：归还预留并置 expired，幂等。
  Future<int> expireStaleSessions({required DateTime now});

  /// 心跳续约。
  Future<void> renewLease({required String sessionId, required DateTime now});

  /// §10.1：恢复前置——无论是否超时，归还所有本地 active 会话的预留。
  Future<int> closeAllActiveSessions({required DateTime now});
}
