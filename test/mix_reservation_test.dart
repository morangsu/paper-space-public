import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/format.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 真机上抓到的两个 bug 的回归测试（v3.0.1 修复）。
///
/// 1. 模式 B 曾把账本清成 {"1":{"r":0,"n":0}} → 结束时不知道还给哪一科，
///    deck 1 的 reserved_review 永久卡在 5。
/// 2. 模式 B 从不往 daily_counters 加预留，归还时却去减 → 减成负数。
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  final now = DateTime.utc(2026, 12, 14, 3);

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

  Future<void> mkDue(int deckId, int i) async {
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
    await db
        .into(db.cards)
        .insert(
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

  Future<int> reserved(int deckId, String key) async {
    final r = await db
        .customSelect(
          'SELECT $key AS v FROM daily_counters WHERE date_local = ? AND deck_id = ?',
          variables: [
            Variable.withString(localDateKey(now)),
            Variable.withInt(deckId),
          ],
        )
        .getSingle();
    return r.read<int>('v');
  }

  for (final mode in MixQuotaMode.values) {
    test('$mode：账本如实记账，结束后各科预留归零且不为负', () async {
      final d1 = await mkDeck('甲');
      final d2 = await mkDeck('乙');
      for (var i = 0; i < 5; i++) {
        await mkDue(d1, i);
      }
      for (var i = 0; i < 6; i++) {
        await mkDue(d2, i);
      }

      final s = await repo.startMixedSession(
        now: now,
        settings: MixSettings(mode: mode, dailyLimit: 50),
      );
      expect(s, isNotNull);
      expect(s!.total, 11);

      // 1) 账本必须记下每科借了多少（不能是空对象）
      final row = await db
          .customSelect(
            'SELECT reserved_by_deck FROM review_sessions WHERE id = ?',
            variables: [Variable.withString(s.sessionId)],
          )
          .getSingle();
      final ledger = row.read<String?>('reserved_by_deck')!;
      expect(ledger, isNot('{}'), reason: '空账本会让额度永久挂死');
      expect(ledger, contains('"1"'));
      expect(ledger, contains('"2"'));

      // 2) 模式 B 不写计数器；其余模式按科目加
      final skip = mode == MixQuotaMode.independent;
      expect(await reserved(d1, 'reserved_review'), skip ? 0 : 5);
      expect(await reserved(d2, 'reserved_review'), skip ? 0 : 6);

      // 3) 一张都没评就结束：各科必须回到 0，且不能为负
      await repo.finishSession(sessionId: s.sessionId, now: now);
      for (final deckId in [d1, d2]) {
        expect(
          await reserved(deckId, 'reserved_review'),
          0,
          reason: '结束后不能残留预留，也不能减成负数',
        );
        expect(await reserved(deckId, 'reserved_new'), 0);
      }
    });
  }

  test('模式 B：评完卡后 review_count 照常累加（统计口径不变）', () async {
    final d1 = await mkDeck('甲');
    final d2 = await mkDeck('乙');
    await mkDue(d1, 0);
    await mkDue(d2, 0);

    final s = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(
        mode: MixQuotaMode.independent,
        dailyLimit: 50,
      ),
    );
    expect(s, isNotNull);

    for (var i = 0; i < s!.cardIds.length; i++) {
      await repo.submitReview(
        sessionId: s.sessionId,
        cardId: s.cardIds[i],
        grade: Grade.good,
        at: now,
        elapsedMs: 1000,
      );
    }
    await repo.finishSession(sessionId: s.sessionId, now: now);

    for (final deckId in [d1, d2]) {
      expect(await reserved(deckId, 'review_count'), 1, reason: '总览今日复习读的就是它');
      expect(await reserved(deckId, 'reserved_review'), 0);
    }
  });

  test('模式 B 的会话不会被该科 reviewPerDay 卡住', () async {
    // 把科目 1 的每日复习上限压到 1，已用满。
    final d1 = await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            name: '甲',
            createdAt: 1000,
            configJson: const Value('{"review_per_day": 1, "session_cap": 20}'),
          ),
        );
    final d2 = await mkDeck('乙');
    await mkDue(d1, 0);
    await mkDue(d2, 0);

    final key = localDateKey(now);
    await db.customStatement(
      'INSERT INTO daily_counters (date_local, deck_id, review_count) VALUES (?, ?, 1)',
      [key, d1],
    );

    final s = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(
        mode: MixQuotaMode.independent,
        dailyLimit: 50,
      ),
    );
    expect(s, isNotNull, reason: '模式 B 有独立上限，不该被单科 reviewPerDay 挡住');

    final card1 = s!.cardIds.firstWhere(
      (id) => s.cardDeckIds[s.cardIds.indexOf(id)] == d1,
    );
    // 不该抛「已达每日复习上限」
    await repo.submitReview(
      sessionId: s.sessionId,
      cardId: card1,
      grade: Grade.good,
      at: now,
      elapsedMs: 1000,
    );
    expect(await reserved(d1, 'review_count'), 2);
  });
}
