part of 'review_repository_impl.dart';

extension _ReviewHelpers on DriftReviewRepository {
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

}
