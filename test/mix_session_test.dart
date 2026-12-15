import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/format.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// v3.0.1：混合会话在库层的真实行为，不是纯函数。
/// 重点验三件事：
///   1. 混合会话落库为 deck_id = NULL（契约原本写 0，撞外键，已改）
///   2. 模式 B 不占单科额度，但 review_count 照常累加（统计口径不变）
///   3. 结束会话按科目分别归还预留
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  final now = DateTime.utc(2026, 12, 14, 3);

  setUp(() {
    db = AppDatabase.inMemory();
    repo = DriftReviewRepository(db);
  });
  tearDown(() async => db.close());

  Future<int> newDeck(String name, {int sessionCap = 20}) => db
      .into(db.decks)
      .insert(
        DecksCompanion.insert(
          name: name,
          createdAt: 1000,
          configJson: Value('{"session_cap": $sessionCap, "new_per_day": 0}'),
        ),
      );

  /// 插一张到期卡（state=2 复习中，due 已过）。
  Future<int> dueCard(int deckId, int dueMinute, {int ord = 0}) async {
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"f","back":"b"}',
            source: 'test',
            createdAt: 1000,
            updatedAt: 1000,
            uid: Value('uid-$deckId-$dueMinute-$ord'),
          ),
        );
    return db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: ord,
            state: 2,
            due: now
                .subtract(Duration(minutes: 100 - dueMinute))
                .millisecondsSinceEpoch,
            stability: const Value(5.0),
            difficulty: const Value(5.0),
            lastReview: Value(
              now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
            ),
          ),
        );
  }

  Future<int> counter(int deckId, String dateKey, String column) async {
    final r = await db
        .customSelect(
          'SELECT $column AS v FROM daily_counters '
          'WHERE date_local = ? AND deck_id = ?',
          variables: [Variable.withString(dateKey), Variable.withInt(deckId)],
        )
        .getSingle();
    return r.read<int>('v');
  }

  test('混合会话落库为 deck_id NULL，两个科目都能进队列', () async {
    final d1 = await newDeck('日语 N2');
    final d2 = await newDeck('英语 CET6');
    await dueCard(d1, 10);
    await dueCard(d2, 20);

    final start = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(mode: MixQuotaMode.sum),
    );
    expect(start, isNotNull);
    expect(start!.total, 2);
    expect(start.deckCount, 2);
    expect(start.deckNames[d1], '日语 N2');
    expect(start.deckNames[d2], '英语 CET6');

    final row = await db
        .customSelect(
          'SELECT deck_id, reserved_by_deck FROM review_sessions WHERE id = ?',
          variables: [Variable.withString(start.sessionId)],
        )
        .getSingle();
    expect(row.read<int?>('deck_id'), isNull, reason: 'NULL 才是混合会话的标识');
    expect(row.read<String?>('reserved_by_deck'), isNotNull);
  });

  test('只有一个科目有到期卡时不建混合会话（契约 §2.2）', () async {
    final d1 = await newDeck('唯一科目');
    await dueCard(d1, 10);
    final start = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(mode: MixQuotaMode.sum),
    );
    expect(start, isNull, reason: '单科目混合没有意义，入口本就该隐藏');
  });

  test('模式 B：不占单科额度，但 review_count 照常累加', () async {
    final d1 = await newDeck('科目一');
    final d2 = await newDeck('科目二');
    final c1 = await dueCard(d1, 10);
    final c2 = await dueCard(d2, 20);
    final dateKey = localDateKey(now);

    final start = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(
        mode: MixQuotaMode.independent,
        dailyLimit: 50,
      ),
    );
    expect(start!.total, 2);

    // 模式 B 不预留单科额度
    expect(await counter(d1, dateKey, 'reserved_review'), 0);
    expect(await counter(d2, dateKey, 'reserved_review'), 0);

    for (final cardId in [c1, c2]) {
      await repo.submitReview(
        sessionId: start.sessionId,
        cardId: cardId,
        grade: Grade.good,
        at: now,
        elapsedMs: 1000,
      );
    }

    // 统计口径不变：review_count 必须上涨
    for (final deckId in [d1, d2]) {
      expect(
        await counter(deckId, dateKey, 'review_count'),
        1,
        reason: '总览的今日复习读的就是它',
      );
      expect(
        await counter(deckId, dateKey, 'reserved_review'),
        0,
        reason: '没预留就不该被减成负数',
      );
    }

    // 复习日志按卡片所属科目记录，口径与单科一致
    final logs = await db.customSelect('SELECT card_id FROM review_logs').get();
    expect(logs, hasLength(2));
  });

  test('模式 A：按科目预留，结束会话后各科预留归零', () async {
    final d1 = await newDeck('科目一');
    final d2 = await newDeck('科目二');
    await dueCard(d1, 10);
    await dueCard(d2, 20);
    final dateKey = localDateKey(now);

    final start = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(mode: MixQuotaMode.sum),
    );
    expect(start!.reservedReviewByDeck[d1], 1);
    expect(start.reservedReviewByDeck[d2], 1);
    expect(await counter(d1, dateKey, 'reserved_review'), 1);
    expect(await counter(d2, dateKey, 'reserved_review'), 1);

    // 一张都没评就结束：两科的预留都要还回去。
    await repo.finishSession(sessionId: start.sessionId, now: now);
    expect(await counter(d1, dateKey, 'reserved_review'), 0);
    expect(await counter(d2, dateKey, 'reserved_review'), 0);
  });

  test('租约超时的混合会话也按科目归还预留', () async {
    final d1 = await newDeck('科目一');
    final d2 = await newDeck('科目二');
    await dueCard(d1, 10);
    await dueCard(d2, 20);
    final dateKey = localDateKey(now);

    final start = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(mode: MixQuotaMode.sum),
    );
    expect(start, isNotNull);

    await repo.expireStaleSessions(now: now.add(const Duration(minutes: 10)));

    for (final deckId in [d1, d2]) {
      expect(
        await counter(deckId, dateKey, 'reserved_review'),
        0,
        reason: '超时也要把各科额度还回去',
      );
    }
  });
}
