import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/format.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// v3.0.2：启动时清理残留的活跃会话。
///
/// 为什么需要：status=0 的会话占着 daily_counters 的预留。进程被杀、崩溃、
/// 或页面被保活后一直续租，预留就永远挂着（真机实测 deck 1 卡在 5）。
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  final now = DateTime.utc(2026, 12, 14, 3);

  /// 会话开在**昨天**、清理发生在**今天**。
  ///
  /// v3.15 起清理只关「不是今天」的会话（今天的要留着供中断恢复），
  /// 所以测跨天清理必须真的跨天——同一个 `now` 开的会话现在**不会**被清，
  /// 那是新行为，见最后一条测试。
  final yesterday = now.subtract(const Duration(days: 1));

  setUp(() {
    db = AppDatabase.inMemory();
    repo = DriftReviewRepository(db);
  });
  tearDown(() async => db.close());

  Future<int> mkDeck(String n) => db
      .into(db.decks)
      .insert(
        DecksCompanion.insert(
          name: n,
          createdAt: 1000,
          configJson: const Value('{}'),
        ),
      );

  Future<int> mkDue(int deckId, int i) async {
    final nid = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"f","back":"b"}',
            source: 't',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
    return db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: nid,
            deckId: deckId,
            ord: i,
            state: 2,
            // 相对**昨天**算到期：会话在昨天开，卡必须在那时已经 due，
            // 否则 startSession 取不到卡（它按传入的 now 比 due）。
            due: yesterday
                .subtract(const Duration(hours: 1))
                .millisecondsSinceEpoch,
            stability: const Value(5.0),
            difficulty: const Value(5.0),
          ),
        );
  }

  /// 某一天某科的预留。
  ///
  /// [at] 默认今天；查**昨天**开的会话要用 `at: yesterday` —— 那笔预留
  /// 记在昨天的计数器行上（会话按它自己的 date_local 记账）。
  Future<int> reserved(int deckId, {DateTime? at}) async {
    final r = await db
        .customSelect(
          'SELECT reserved_review AS v FROM daily_counters WHERE date_local = ? AND deck_id = ?',
          variables: [
            Variable.withString(localDateKey(at ?? now)),
            Variable.withInt(deckId),
          ],
        )
        .getSingle();
    return r.read<int>('v');
  }

  test('启动清理：残留的单科会话被结束，且该科预留归还', () async {
    final d1 = await mkDeck('甲');
    final d2 = await mkDeck('乙');
    await mkDue(d1, 0);
    await mkDue(d2, 0);

    // 各开一轮单科会话（不结束），模拟进程被杀。会话是**昨天**的。
    final s1 = await repo.startSession(deckId: d1, now: yesterday);
    expect(s1, isNotNull);
    expect(await reserved(d1, at: yesterday), s1!.total);

    // 今天启动清理：昨天的会话要作废，额度归还。
    final closed = await repo.closeAllActiveSessions(now: now);
    expect(closed, 1);
    expect(await reserved(d1, at: yesterday), 0, reason: '预留必须还回去');

    // 会话行还在（只是状态变了），便于排查
    final row = await db
        .customSelect(
          'SELECT status FROM review_sessions WHERE id = ?',
          variables: [Variable.withString(s1.sessionId)],
        )
        .getSingle();
    expect(row.read<int>('status'), 2, reason: '2 = expired');
  });

  test('启动清理：混合会话也按科目归还，不会只还某一科', () async {
    final d1 = await mkDeck('甲');
    final d2 = await mkDeck('乙');
    for (var i = 0; i < 3; i++) {
      await mkDue(d1, i);
    }
    for (var i = 0; i < 4; i++) {
      await mkDue(d2, i);
    }

    final s = await repo.startMixedSession(
      now: yesterday,
      settings: const MixSettings(mode: MixQuotaMode.sum),
    );
    expect(s, isNotNull);
    expect(s!.total, 7);
    expect(await reserved(d1, at: yesterday), 3);
    expect(await reserved(d2, at: yesterday), 4);

    await repo.closeAllActiveSessions(now: now);

    expect(await reserved(d1, at: yesterday), 0);
    expect(await reserved(d2, at: yesterday), 0);
  });

  test('启动清理：已结束的会话不受影响，不重复归还', () async {
    final d1 = await mkDeck('甲');
    await mkDue(d1, 0);

    final s = await repo.startSession(deckId: d1, now: yesterday);
    await repo.finishSession(sessionId: s!.sessionId, now: yesterday);
    expect(await reserved(d1, at: yesterday), 0);

    // 再清理一次：不能把 reserved 减成负数
    final closed = await repo.closeAllActiveSessions(now: now);
    expect(closed, 0);
    expect(await reserved(d1, at: yesterday), 0);
  });

  test('反复清理不会把预留减成负数（真机踩过 -5）', () async {
    final d1 = await mkDeck('甲');
    await mkDue(d1, 0);
    final s = await repo.startSession(deckId: d1, now: yesterday);
    expect(s, isNotNull);
    expect(await reserved(d1, at: yesterday), 1);

    // 模拟真机状态：会话行说预留了 5，但计数器只加过 1（历史脏数据/
    // 重复清理都会造成这种不一致）。清理必须把它夹到 0，不能减成 -4。
    await db.customStatement(
      'UPDATE review_sessions SET reserved_review = 5 WHERE id = ?',
      [s!.sessionId],
    );
    await repo.closeAllActiveSessions(now: now);

    expect(await reserved(d1, at: yesterday), 0, reason: '夹到 0，绝不能为负');
  });

  test('启动清理**不关今天的会话**（v3.15：要留着供中断恢复）', () async {
    final d1 = await mkDeck('甲');
    await mkDue(d1, 0);
    final s = await repo.startSession(deckId: d1, now: now);
    expect(s, isNotNull);
    final before = await reserved(d1);
    expect(before, 1);

    final closed = await repo.closeAllActiveSessions(now: now);

    expect(closed, 0, reason: '今天的会话不该被关掉');
    expect(await reserved(d1), before, reason: '额度也留着，用户回来还要用');

    final row = await db
        .customSelect(
          'SELECT status FROM review_sessions WHERE id = ?',
          variables: [Variable.withString(s!.sessionId)],
        )
        .getSingle();
    expect(row.read<int>('status'), 0, reason: '仍是活跃态，才谈得上恢复');
  });

  test('启动清理不动复习日志与卡片（只碰会话与预留）', () async {
    final d1 = await mkDeck('甲');
    final c1 = await mkDue(d1, 0);
    final s = await repo.startSession(deckId: d1, now: yesterday);
    await repo.submitReview(
      sessionId: s!.sessionId,
      cardId: c1,
      grade: Grade.good,
      at: yesterday,
      elapsedMs: 1000,
    );

    await repo.closeAllActiveSessions(now: now);

    final logs = await db
        .customSelect('SELECT COUNT(*) AS c FROM review_logs')
        .getSingle();
    final cards = await db
        .customSelect('SELECT COUNT(*) AS c FROM cards')
        .getSingle();
    expect(logs.read<int>('c'), 1, reason: '复习日志是历史记录，绝不能清');
    expect(cards.read<int>('c'), 1);
  });
}
