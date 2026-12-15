import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/mix_review.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 混合复习也跑 FSRS，因此混合页也要能撤销（v3.18）。
///
/// 混合页 `_grade` 调的是同一个 `submitReview`，里面 `engine.review(...)`
/// 会改写 state/stability/difficulty/due；点错档位同样代价很大。
/// 这里验证两件事：
///   1. 混合评分确实推进了 FSRS 字段；
///   2. 撤销后卡片回到评分前，且模式 B 的计数器不能凭空多出预留
///      （旧 undoLastReview 只看 reserved_by_deck 有没有这科 key，
///      模式 B 账本里同样有 key，撤销会把 reserved_review 多加 1）。
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  final now = DateTime.utc(2026, 12, 15, 3);

  setUp(() {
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
            uid: Value('mu-$deckId-$i'),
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
            lastReview: Value(
              now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
            ),
          ),
        );
  }

  Future<int> counter(int deckId, String column) async {
    final r = await db.customSelect(
      'SELECT $column AS v FROM daily_counters WHERE date_local = ? AND deck_id = ?',
      variables: [
        Variable.withString('2026-12-15'),
        Variable.withInt(deckId),
      ],
    ).getSingle();
    return r.read<int>('v');
  }

  Future<int> sessionReserved(String sessionId) async {
    final r = await db.customSelect(
      'SELECT reserved_review AS v FROM review_sessions WHERE id = ?',
      variables: [Variable.withString(sessionId)],
    ).getSingle();
    return r.read<int>('v');
  }

  test('混合评分走 FSRS 且撤销后卡片回归、模式 B 不留假预留', () async {
    final d1 = await mkDeck('甲');
    final d2 = await mkDeck('乙');
    await mkDue(d1, 0);
    await mkDue(d1, 1);
    await mkDue(d2, 0);
    // 默认模式 B（独立上限）：不往 daily_counters 写预留。
    final s = await repo.startMixedSession(
      now: now,
      settings: const MixSettings(),
    );
    expect(s, isNotNull, reason: '两个科目都有到期卡必须能开混合会话');
    final cardId = s!.cardIds.first;
    final deckId = s.cardDeckIds.first;
    final reservedBefore = await sessionReserved(s.sessionId);
    expect(await counter(deckId, 'reserved_review'), 0,
        reason: '模式 B 本来就不写计数器预留');

    final before = await repo.snapshotOf(cardId);
    final at = now.add(const Duration(seconds: 2));
    await repo.submitReview(
      sessionId: s.sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: at,
      elapsedMs: 2000,
    );
    final after = await repo.snapshotOf(cardId);
    expect(after.reps, before.reps + 1, reason: '前置：评分确实走了 FSRS');
    expect(after.lastReview, at.millisecondsSinceEpoch);
    expect(
      after.stability != before.stability ||
          after.state != before.state ||
          after.due != before.due,
      isTrue,
      reason: '混合页的 submitReview 必须真的推进 FSRS 状态',
    );
    expect(await counter(deckId, 'review_count'), 1);
    expect(await counter(deckId, 'reserved_review'), 0);

    await repo.undoLastReview(
      sessionId: s.sessionId,
      cardId: cardId,
      reviewedAt: at,
      snapshot: before,
      siblingCardIds: const [],
    );
    final restored = await repo.snapshotOf(cardId);
    expect(restored.state, before.state);
    expect(restored.stepIdx, before.stepIdx);
    expect(restored.stability, before.stability);
    expect(restored.difficulty, before.difficulty);
    expect(restored.due, before.due);
    expect(restored.lastReview, before.lastReview);
    expect(restored.reps, before.reps);
    expect(restored.lapses, before.lapses);
    expect(restored.leech, before.leech);
    expect(await counter(deckId, 'review_count'), 0);
    expect(await counter(deckId, 'reserved_review'), 0,
        reason: '模式 B 撤销不能把 reserved_review 加成正数（假预留）');
    expect(await sessionReserved(s.sessionId), reservedBefore,
        reason: '会话预留要回到评分前');
  });
}
