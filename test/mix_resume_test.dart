import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/review_repository.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 混合复习的中断恢复与预留归还（v3.16）。
///
/// 两个真机上暴露出来的问题：
///
/// 1. 混合会话**从来没存过队列**（主键为 NULL 的会话行里 mix_queue_json 恒空），
///    退出再进就是新开一批，进度丢失。
/// 2. 离开页面只走 dispose()，不归还预留；v3.15 起启动清理只关「不是今天」的
///    会话，所以当天来回进出几次，各科 reserved_review 会按「次数 × 上限」叠加
///    （真机：deck 4 从 57 涨到 77），当天的复习额度被悄悄吃掉。
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  final now = DateTime.utc(2026, 12, 15, 3);
  final tomorrow = now.add(const Duration(days: 1));

  setUp(() async {
    db = AppDatabase.inMemory();
    repo = DriftReviewRepository(db);
  });
  tearDown(() async => db.close());

  Future<int> mkDeck(String name) => db.into(db.decks).insert(
        DecksCompanion.insert(
          name: name,
          createdAt: 1000,
          configJson: const Value(
            '{"new_per_day":20,"review_per_day":200,"session_cap":20}',
          ),
        ),
      );

  Future<int> mkDue(int deckId, int i) async {
    final nid = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"f","back":"b"}',
            source: 't',
            createdAt: 1000,
            updatedAt: 1000,
            uid: Value('m-$deckId-$i'),
          ),
        );
    return db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: nid,
            deckId: deckId,
            ord: i,
            state: 2,
            due: now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
            stability: const Value(5.0),
            difficulty: const Value(5.0),
          ),
        );
  }

  Future<int> reservedOf(int deckId) async {
    final row = await db.customSelect(
      'SELECT reserved_review FROM daily_counters '
      'WHERE date_local = ? AND deck_id = ?',
      variables: [
        Variable.withString('2026-12-15'),
        Variable.withInt(deckId),
      ],
    ).getSingleOrNull();
    return row?.read<int>('reserved_review') ?? 0;
  }

  /// 造两个都有到期卡的科目——混合复习要求 >= 2 个科目才开得起来。
  Future<({int a, int b, MixSessionStart session})> seedMix({
    MixSettings settings = const MixSettings(),
  }) async {
    final a = await mkDeck('甲');
    final b = await mkDeck('乙');
    await mkDue(a, 0);
    await mkDue(a, 1);
    await mkDue(b, 0);
    final session = await repo.startMixedSession(
      now: now,
      settings: settings,
    );
    expect(session, isNotNull, reason: '两个科目都有到期卡时必须能开混合会话');
    return (a: a, b: b, session: session!);
  }

  test('混合会话把队列与科目一起存进 mix_queue_json', () async {
    final s = await seedMix();
    final row = await (db.select(db.reviewSessions)
          ..where((t) => t.id.equals(s.session.sessionId)))
        .getSingle();
    expect(row.mixQueueJson, isNotNull,
        reason: '混合队列本来就没存过，退出再进等于丢进度');
    expect(row.mixQueueJson, contains('cardIds'));
    expect(row.mixQueueJson, contains('deckIds'));
    expect(row.mixQueueJson, contains('deckNames'));
  });

  test('同一天内能恢复混合会话，并带回科目归属', () async {
    final s = await seedMix();
    final resume = await repo.resumableMixedSession(now: now);
    expect(resume, isNotNull, reason: '同一天应当可恢复');
    expect(resume!.sessionId, s.session.sessionId);
    expect(resume.total, s.session.total);
    expect(resume.remaining, s.session.total);
    // 每张卡都要有科目归属——恢复后画科目胶囊靠它。
    expect(resume.cardDeckIds.length, resume.cardIds.length);
    expect(resume.deckNames.length, greaterThanOrEqualTo(2));
  });

  test('恢复时剔除本轮已评分的卡，并保持卡与科目一一对应', () async {
    final s = await seedMix();
    final firstCard = s.session.cardIds.first;
    final firstDeck = s.session.cardDeckIds.first;
    await repo.submitReview(
      sessionId: s.session.sessionId,
      cardId: firstCard,
      grade: Grade.good,
      at: now,
      elapsedMs: 1000,
    );

    final resume = await repo.resumableMixedSession(now: now);
    expect(resume, isNotNull);
    expect(resume!.cardIds.contains(firstCard), isFalse, reason: '已评的要剔除');
    expect(resume.remaining, resume.total - 1);
    // 剔除之后科目数组不能错位（下标必须跟着卡走，不能整段平移）。
    final idx = resume.cardIds.indexOf(s.session.cardIds[1]);
    expect(idx, isNot(-1));
    expect(resume.cardDeckIds[idx], s.session.cardDeckIds[1]);
    expect(resume.cardDeckIds.contains(firstDeck), isTrue);
  });

  test('跨天不恢复混合会话', () async {
    await seedMix();
    expect(await repo.resumableMixedSession(now: tomorrow), isNull,
        reason: '隔天应该进新一天的复习');
  });

  test('全部评完就不算可恢复', () async {
    final s = await seedMix();
    for (var i = 0; i < s.session.cardIds.length; i++) {
      await repo.submitReview(
        sessionId: s.session.sessionId,
        cardId: s.session.cardIds[i],
        grade: Grade.good,
        at: now,
        elapsedMs: 1000,
      );
    }
    expect(await repo.resumableMixedSession(now: now), isNull);
  });

  test('结束混合会话后各科预留全部归还', () async {
    // 用 A 求和模式：它真的往 daily_counters 加预留。
    // 默认的 B（独立上限）刻意不占各科额度，账本里只记「借了多少」。
    final s = await seedMix(settings: const MixSettings(mode: MixQuotaMode.sum));
    expect(await reservedOf(s.a), greaterThan(0), reason: '开批时应当预留');
    expect(await reservedOf(s.b), greaterThan(0));

    await repo.finishSession(
      sessionId: s.session.sessionId,
      now: now,
    );
    expect(await reservedOf(s.a), 0, reason: '结束后甲科的预留必须归零');
    expect(await reservedOf(s.b), 0, reason: '结束后乙科的预留必须归零');
  });

  test('前一晚的混合会话没结束，再开一批时旧预留被回收', () async {
    // 这一条走的是「兜底」路径：恢复找不到可用会话（队列空 / 老数据没存队列）时，
    // 开新批之前必须先把今天还开着的混合会话关掉并归还预留，
    // 否则它们一直占着各科额度直到 5 分钟租约过期。
    const sumMode = MixSettings(mode: MixQuotaMode.sum);
    final s = await seedMix(settings: sumMode);
    final beforeA = await reservedOf(s.a);
    final beforeB = await reservedOf(s.b);
    expect(beforeA, greaterThan(0));

    // 不结束、也不走恢复，直接再开一批（模拟兜底路径）。
    final second = await repo.startMixedSession(now: now, settings: sumMode);
    expect(second, isNotNull);

    // 此时旧会话应已关闭，库里只剩一个活跃的混合会话。
    final active = await db.customSelect(
      'SELECT COUNT(*) AS c FROM review_sessions '
      "WHERE deck_id IS NULL AND date_local = '2026-12-15' AND status = 0",
    ).getSingle();
    expect(active.read<int>('c'), 1, reason: '旧的开着的混合会话必须被回收');

    // 预留不叠加：等于新一批的预留，而不是两批之和。
    final afterA = await reservedOf(s.a);
    final afterB = await reservedOf(s.b);
    expect(afterA + afterB, lessThanOrEqualTo(beforeA + beforeB),
        reason: '旧预留没被回收就会在这里翻倍');
  });

  test('反复开混合会话再结束，预留不会累积', () async {
    const sumMode = MixSettings(mode: MixQuotaMode.sum);
    final s = await seedMix(settings: sumMode);
    // 模拟用户来回进出：每次都是一批新的 + 立即结束。
    for (var i = 0; i < 3; i++) {
      final batch = await repo.startMixedSession(
        now: now,
        settings: sumMode,
      );
      if (batch != null) {
        await repo.finishSession(sessionId: batch.sessionId, now: now);
      }
    }
    await repo.finishSession(sessionId: s.session.sessionId, now: now);
    expect(await reservedOf(s.a), 0, reason: '来回进出不该把额度吃掉');
    expect(await reservedOf(s.b), 0);
  });
}
