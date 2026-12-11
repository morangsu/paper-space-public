import '../cards/models.dart';
import 'fsrs.dart';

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

abstract interface class ReviewRepository {
  /// 取卡 + 预留，同一事务（§6.1 步骤 3）。
  Future<SessionStart?> startSession({required int deckId, required DateTime now});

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
