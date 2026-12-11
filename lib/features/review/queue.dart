/// 取卡决策表的纯函数实现（§6.1），与 SQL 层的同一套算术，便于单测固定表格语义。
class QueueCandidate {
  const QueueCandidate({required this.cardId, required this.due});

  final int cardId;
  final DateTime due;
}

class QueuePlan {
  const QueuePlan({required this.dueCardIds, required this.newCardIds});

  final List<int> dueCardIds;
  final List<int> newCardIds;

  int get total => dueCardIds.length + newCardIds.length;
  bool get isEmpty => total == 0;
}

/// R = review/day − review_count − reserved_review（reserved_review 已含新卡预留）
/// C = min(session_cap, R)
/// 1) 先取到期旧卡 K1 = min(due.cards, C)
/// 2) 再取新卡 N = min(new/day − new_count − reserved_new, R − K1, C − K1)
QueuePlan planQueue({
  required int reviewRemaining,
  required int newRemaining,
  required int sessionCap,
  required List<QueueCandidate> dueCards,
  required List<QueueCandidate> newCards,
}) {
  final r = reviewRemaining;
  if (r <= 0) return const QueuePlan(dueCardIds: [], newCardIds: []);
  final c = sessionCap < r ? sessionCap : r;

  final dueSorted = [...dueCards]..sort((a, b) => a.due.compareTo(b.due));
  final newSorted = [...newCards]..sort((a, b) => a.due.compareTo(b.due));

  final k1 = dueSorted.length < c ? dueSorted.length : c;
  final dueTaken = [for (var i = 0; i < k1; i++) dueSorted[i].cardId];

  var n = newRemaining;
  if (n > r - k1) n = r - k1;
  if (n > c - k1) n = c - k1;
  if (n > newSorted.length) n = newSorted.length;
  if (n < 0) n = 0;
  final newTaken = [for (var i = 0; i < n; i++) newSorted[i].cardId];

  return QueuePlan(dueCardIds: dueTaken, newCardIds: newTaken);
}
