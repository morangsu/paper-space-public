import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// v3.8「再学 N 张新卡」。
///
/// 守住边界：**只放宽每日新卡上限，不放宽每日复习总闸**。
/// 一天之内想多学几张新卡是合理需求；把总闸也放宽就成了「一键无限刷」，
/// 会毁掉 FSRS 依赖的间隔。
void main() {
  late AppDatabase db;
  late DriftDeckRepository decks;
  late DriftCardRepository cards;
  late DriftReviewRepository reviews;

  setUp(() async {
    db = AppDatabase.inMemory();
    decks = DriftDeckRepository(db);
    cards = DriftCardRepository(db);
    reviews = DriftReviewRepository(db);
  });

  tearDown(() async => db.close());

  Future<int> deckWith({
    required int newPerDay,
    required int reviewPerDay,
    required int sessionCap,
    required int cardCount,
  }) async {
    final deck = await decks.createDeck(
      '再学新卡',
      config: DeckConfig(
        newPerDay: newPerDay,
        reviewPerDay: reviewPerDay,
        sessionCap: sessionCap,
      ),
    );
    for (var i = 0; i < cardCount; i++) {
      await cards.createBasicCard(
        deckId: deck.id,
        front: '问 $i',
        back: '答 $i',
      );
    }
    return deck.id;
  }

  /// 把「今日已学」手动记成指定值。
  ///
  /// 必须先跑一次 quota() —— daily_counters 的当日行是由它（和 startSession）
  /// INSERT OR IGNORE 出来的。直接 UPDATE 一张还没有行的表等于什么都没做，
  /// 测试就会在「额度其实没被用掉」的前提下得出假结论。
  Future<void> seedCounters({
    required int deckId,
    required DateTime now,
    int newCount = 0,
    int reviewCount = 0,
  }) async {
    await reviews.quota(deckId: deckId, now: now);
    await db.customStatement(
      'UPDATE daily_counters SET new_count = ?, review_count = ? '
      'WHERE deck_id = ? AND date_local = ?',
      [newCount, reviewCount, deckId, _dateKey(now)],
    );
    final check = await reviews.quota(deckId: deckId, now: now);
    expect(check.newCount, newCount, reason: '前提：计数已真的写进去');
    expect(check.reviewCount, reviewCount, reason: '前提：计数已真的写进去');
  }

  test('新卡额度用完时，普通开批取不到卡', () async {
    final deckId = await deckWith(
      newPerDay: 2,
      reviewPerDay: 20,
      sessionCap: 10,
      cardCount: 10,
    );
    final now = DateTime.now().toUtc();
    await seedCounters(deckId: deckId, now: now, newCount: 2);

    final session = await reviews.startSession(deckId: deckId, now: now);
    expect(session, isNull, reason: '新卡额度用完、又没有到期旧卡 → 取不到卡');
  });

  test('extraNew 能突破新卡上限，继续取到新卡', () async {
    final deckId = await deckWith(
      newPerDay: 2,
      reviewPerDay: 20,
      sessionCap: 10,
      cardCount: 10,
    );
    final now = DateTime.now().toUtc();
    await seedCounters(deckId: deckId, now: now, newCount: 2);

    final session = await reviews.startSession(
      deckId: deckId,
      now: now,
      extraNew: 5,
    );
    expect(session, isNotNull, reason: 'extraNew 应该放宽新卡额度');
    // 上限 = 2 + 5 = 7，今日已用 2 → 还剩 5；sessionCap 10 不构成约束。
    expect(session!.reservedNew, 5);
  });

  test('extraNew 不放宽每日复习总闸', () async {
    final deckId = await deckWith(
      newPerDay: 2,
      reviewPerDay: 3,
      sessionCap: 10,
      cardCount: 10,
    );
    final now = DateTime.now().toUtc();
    // 今天的复习总量已经顶到闸门（reviewPerDay = 3）。
    await seedCounters(deckId: deckId, now: now, reviewCount: 3);

    final session = await reviews.startSession(
      deckId: deckId,
      now: now,
      extraNew: 5,
    );
    expect(
      session,
      isNull,
      reason: 'reviewRemaining <= 0 时一律不取卡，extraNew 不能绕开总闸',
    );
  });

  test('extraNew 为 0 时行为与旧版完全一致', () async {
    final deckId = await deckWith(
      newPerDay: 3,
      reviewPerDay: 20,
      sessionCap: 5,
      cardCount: 10,
    );
    final now = DateTime.now().toUtc();

    final plain = await reviews.startSession(deckId: deckId, now: now);
    expect(plain!.reservedNew, 3);
    await reviews.finishSession(sessionId: plain.sessionId, now: now);

    // 换一个时刻：会话 id 是「s-<毫秒>-<科目>-<张数>」，
    // 同一毫秒同科目同张数会撞主键。
    final later = now.add(const Duration(seconds: 1));
    final zero = await reviews.startSession(
      deckId: deckId,
      now: later,
      extraNew: 0,
    );
    expect(zero!.reservedNew, 3, reason: 'extraNew=0 不应改变任何结果');
  });
}

/// 与 review_repository_impl 的 localDateKey 同格式（本地日期 yyyy-MM-dd）。
String _dateKey(DateTime utc) {
  final local = utc.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}
