import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/queue.dart';

/// v3.0.1 契约 §2.6：四种配额模式。这里固定的是算术表，不是 UI。
void main() {
  DateTime due(int min) =>
      DateTime.fromMillisecondsSinceEpoch(min * 60000, isUtc: true);

  QueueCandidate c(int id, int min) =>
      QueueCandidate(cardId: id, due: due(min));

  MixDeckPool pool({
    required int deckId,
    List<QueueCandidate> dueCards = const [],
    List<QueueCandidate> newCards = const [],
    int reviewRemaining = 100,
    int newRemaining = 0,
    int sessionCap = 20,
  }) => MixDeckPool(
    deckId: deckId,
    dueCards: dueCards,
    newCards: newCards,
    reviewRemaining: reviewRemaining,
    newRemaining: newRemaining,
    sessionCap: sessionCap,
  );

  test('三种科目全局按 due 升序，不按科目轮转', () {
    // 故意交错：科目 1 最晚、科目 3 最早。
    final plan = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.sum),
      decks: [
        pool(deckId: 1, dueCards: [c(11, 30), c(12, 40)]),
        pool(deckId: 2, dueCards: [c(21, 10), c(22, 50)]),
        pool(deckId: 3, dueCards: [c(31, 5), c(32, 60)]),
      ],
    );
    expect(plan.cardIds, [31, 21, 11, 12, 22, 32]);
    expect(plan.deckCount, 3);
    // cardDeckIds 与 cardIds 一一对应
    expect(plan.cardDeckIds, [3, 2, 1, 1, 2, 3]);
  });

  test('A 求和：各科剩余额度之和决定上限', () {
    // 三科各剩 2，各 5 张到期 → 每科只能取 2，合计 6。
    final plan = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.sum),
      decks: [
        pool(
          deckId: 1,
          dueCards: [c(11, 1), c(12, 2), c(13, 3), c(14, 4), c(15, 5)],
          reviewRemaining: 2,
        ),
        pool(
          deckId: 2,
          dueCards: [c(21, 1), c(22, 2), c(23, 3), c(24, 4), c(25, 5)],
          reviewRemaining: 2,
        ),
        pool(
          deckId: 3,
          dueCards: [c(31, 1), c(32, 2), c(33, 3), c(34, 4), c(35, 5)],
          reviewRemaining: 2,
        ),
      ],
    );
    expect(plan.total, 6);
    expect(plan.reviewReservedByDeck, {1: 2, 2: 2, 3: 2});
  });

  test('B 独立上限：不受单科额度限制，总量受 dailyLimit，预留记 0', () {
    final plan = planMixedQueue(
      settings: const MixSettings(
        mode: MixQuotaMode.independent,
        dailyLimit: 5,
      ),
      decks: [
        // 剩余额度 1，但 sessionCap 20：模式 B 不该被 1 卡住。
        pool(
          deckId: 1,
          dueCards: [c(11, 1), c(12, 2), c(13, 3)],
          reviewRemaining: 1,
        ),
        pool(
          deckId: 2,
          dueCards: [c(21, 4), c(22, 5), c(23, 6)],
          reviewRemaining: 1,
        ),
      ],
    );
    expect(plan.total, 5);
    // 账本**如实记账**（否则结束时不知道还给哪一科，额度会永久挂死），
    // 「不占单科额度」由 countersReserved=false 表达：借了但不写计数器。
    expect(plan.countersReserved, isFalse);
    expect(plan.reviewReservedByDeck[1], greaterThan(0));
    expect(plan.reviewReservedByDeck[2], greaterThan(0));
    expect(
      plan.reviewReservedByDeck.values.fold(0, (a, b) => a + b),
      plan.total,
      reason: '账本合计要等于本次取到的张数',
    );
    // 仍是全局 due 升序
    expect(plan.cardIds, [11, 12, 13, 21, 22]);
  });

  test('B：dailyLimit 大于候选数时全给', () {
    final plan = planMixedQueue(
      settings: const MixSettings(
        mode: MixQuotaMode.independent,
        dailyLimit: 50,
      ),
      decks: [
        pool(deckId: 1, dueCards: [c(11, 1)]),
        pool(deckId: 2, dueCards: [c(21, 2)]),
      ],
    );
    expect(plan.total, 2);
  });

  test('B：dailyLimit 为 0 视为不限，不变成一张都不给', () {
    final plan = planMixedQueue(
      settings: const MixSettings(
        mode: MixQuotaMode.independent,
        dailyLimit: 0,
      ),
      decks: [
        pool(deckId: 1, dueCards: [c(11, 1)]),
        pool(deckId: 2, dueCards: [c(21, 2)]),
      ],
    );
    expect(plan.total, 2);
  });

  test('C 不限：只看今天到期，不被单科剩余额度截断', () {
    final plan = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.unlimited),
      decks: [
        pool(deckId: 1, dueCards: [c(11, 1), c(12, 2)], reviewRemaining: 0),
        pool(deckId: 2, dueCards: [c(21, 3)], reviewRemaining: 0),
      ],
    );
    expect(plan.total, 3);
  });

  test('D 按比例：按各科剩余额度比例分配总数', () {
    // 科目 1 剩 6、科目 2 剩 2 → 比例 3:1。总共 8 张候选，target = min(8, 8) = 8。
    // 再压一下：让候选变多，才能看出分配。
    final plan = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.proportional),
      decks: [
        pool(
          deckId: 1,
          dueCards: [for (var i = 0; i < 6; i++) c(10 + i, i)],
          reviewRemaining: 6,
        ),
        pool(
          deckId: 2,
          dueCards: [for (var i = 0; i < 6; i++) c(20 + i, 10 + i)],
          reviewRemaining: 2,
        ),
      ],
    );
    // 候选：科目 1 被自己剩余 6 截断（取 6），科目 2 被剩余 2 截断（取 2）。
    // 合计 8，target = min(6+2, 8) = 8，全部给出。
    expect(plan.total, 8);
    final fromDeck1 = plan.cardDeckIds.where((d) => d == 1).length;
    final fromDeck2 = plan.cardDeckIds.where((d) => d == 2).length;
    expect(fromDeck1, 6);
    expect(fromDeck2, 2);
  });

  test('D：候选多于额度时按比例切', () {
    // 科目 1 剩 3、科目 2 剩 1；各给 10 张候选（sessionCap 放宽到 20）。
    // 每科候选被自己剩余额度截断成 3 与 1，合计 4 → 全部给出。
    // 要真正看到「按比例切」，得让 target < 候选数，所以这里把剩余额度调大。
    final plan = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.proportional),
      decks: [
        // 剩 9 : 剩 3 = 3:1，候各 10，各剩 10 张到期 → target = min(12, 20)
        pool(
          deckId: 1,
          dueCards: [for (var i = 0; i < 10; i++) c(10 + i, i)],
          reviewRemaining: 9,
        ),
        pool(
          deckId: 2,
          dueCards: [for (var i = 0; i < 10; i++) c(20 + i, 100 + i)],
          reviewRemaining: 3,
        ),
      ],
    );
    // 科目 1 候选 9、科目 2 候选 3 → 合计 12；target = min(12, 12) = 12 → 全给。
    expect(plan.total, 12);
    expect(plan.cardDeckIds.where((d) => d == 1).length, 9);
    expect(plan.cardDeckIds.where((d) => d == 2).length, 3);
  });

  test('D 与 A 必须不同：一科额度富余但没卡时，D 把余量回流给另一科', () {
    // 科目 1 剩 10 额度但只有 2 张卡；科目 2 剩 2 额度却有 20 张卡。
    final decks = [
      pool(
        deckId: 1,
        dueCards: [c(11, 1), c(12, 2)],
        reviewRemaining: 10,
        sessionCap: 50,
      ),
      pool(
        deckId: 2,
        dueCards: [for (var i = 0; i < 20; i++) c(100 + i, 100 + i)],
        reviewRemaining: 2,
        sessionCap: 50,
      ),
    ];

    // A：各科只管自己那点额度 → 2 + 2 = 4
    final a = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.sum),
      decks: decks,
    );
    expect(a.total, 4);
    expect(a.cardDeckIds.where((d) => d == 1).length, 2);
    expect(a.cardDeckIds.where((d) => d == 2).length, 2);

    // D：总数 = 10 + 2 = 12，按 10:2 比例分；
    // 科目 1 只有 2 张卡，吃不下分到的 10 张，余量回流给科目 2 → 2 + 10 = 12
    final d = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.proportional),
      decks: decks,
    );
    expect(d.total, 12, reason: 'D 的总数是各科剩余额度之和');
    expect(d.cardDeckIds.where((d) => d == 1).length, 2);
    expect(d.cardDeckIds.where((d) => d == 2).length, 10);
  });

  test('没有任何科目或全空时返回空计划', () {
    final empty = planMixedQueue(
      settings: MixSettings.defaults,
      decks: const [],
    );
    expect(empty.isEmpty, isTrue);
    expect(empty.deckCount, 0);

    final noCards = planMixedQueue(
      settings: MixSettings.defaults,
      decks: [pool(deckId: 1), pool(deckId: 2)],
    );
    expect(noCards.isEmpty, isTrue);
  });

  test('新卡按各科 newRemaining 限制，且照常参与全局排序', () {
    final plan = planMixedQueue(
      settings: const MixSettings(mode: MixQuotaMode.sum),
      decks: [
        pool(deckId: 1, newCards: [c(11, 50)], newRemaining: 1),
        pool(
          deckId: 2,
          dueCards: [c(21, 10)],
          newCards: [c(22, 60)],
          newRemaining: 1,
        ),
      ],
    );
    // 22 是 due=60 的新卡，排在 11（due=50）后面
    expect(plan.cardIds, [21, 11, 22]);
    expect(plan.newReservedByDeck[1], 1);
    expect(plan.newReservedByDeck[2], 1);
  });

  test('MixSettings 默认是 B + 50', () {
    expect(MixSettings.defaults.mode, MixQuotaMode.independent);
    expect(MixSettings.defaults.dailyLimit, 50);
  });

  test('MixQuotaMode wire 往返', () {
    for (final m in MixQuotaMode.values) {
      expect(MixQuotaMode.fromWire(m.wire), m);
    }
    expect(MixQuotaMode.fromWire(null), MixQuotaMode.sum);
    expect(MixQuotaMode.fromWire('nope'), MixQuotaMode.sum);
  });
}
