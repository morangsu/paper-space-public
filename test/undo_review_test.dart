import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/card_snapshot.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 撤销评分（v3.14）。
///
/// 这是**数据正确性**功能，测的重点不是「按钮能不能点」，而是
/// **撤销之后库里的状态与评分前逐字段相同**。所以每条测试都对比快照。
void main() {
  late AppDatabase db;
  late DriftReviewRepository repo;
  late int deckId;
  late int cardId;
  late String sessionId;

  final now = DateTime.utc(2026, 12, 15, 2, 0);

  setUp(() async {
    db = AppDatabase.inMemory();
    repo = DriftReviewRepository(db);
    final ts = now.millisecondsSinceEpoch;
    deckId = await db.into(db.decks).insert(
          DecksCompanion.insert(
            name: '撤销科目',
            createdAt: ts,
            configJson: const Value(
              '{"new_per_day":20,"review_per_day":200,"session_cap":20,"auto_bury_siblings":true}',
            ),
          ),
        );
    final noteId = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"问","back":"答"}',
            source: 'test',
            createdAt: ts,
            updatedAt: ts,
            uid: const Value('undo-1'),
          ),
        );
    // 两张同笔记卡：验证撤销会一并解除自动埋藏。
    cardId = await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 0,
            due: ts,
          ),
        );
    await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 1,
            state: 0,
            due: ts,
          ),
        );
    await db.into(db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'),
        );
    final start = await repo.startSession(deckId: deckId, now: now);
    // startSession 在「今天没有可复习的卡」时返回 null——那是测试前置没造好，
    // 直接失败比让后续 NPE 更容易定位。
    expect(start, isNotNull, reason: '前置：应当能开出会话');
    sessionId = start!.sessionId;
  });

  tearDown(() async => db.close());

  Future<CardSnapshot> snap() => repo.snapshotOf(cardId);

  test('撤销后卡片字段与评分前逐字段相同', () async {
    final before = await snap();
    final at = now.add(const Duration(seconds: 3));
    await repo.submitReview(
      sessionId: sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: at,
      elapsedMs: 3000,
    );
    final afterGrade = await snap();
    expect(afterGrade.reps, before.reps + 1, reason: '前置：评分确实改了数据');
    expect(afterGrade.lastReview, at.millisecondsSinceEpoch);

    await repo.undoLastReview(
      sessionId: sessionId,
      cardId: cardId,
      reviewedAt: at,
      snapshot: before,
      siblingCardIds: const [],
    );

    final restored = await snap();
    expect(restored.state, before.state);
    expect(restored.stepIdx, before.stepIdx);
    expect(restored.stability, before.stability);
    expect(restored.difficulty, before.difficulty);
    expect(restored.due, before.due);
    expect(restored.lastReview, before.lastReview, reason: 'lastReview 要回到 null');
    expect(restored.reps, before.reps);
    expect(restored.lapses, before.lapses);
    expect(restored.leech, before.leech);
  });

  test('撤销会删掉那条复习日志', () async {
    final at = now.add(const Duration(seconds: 3));
    await repo.submitReview(
      sessionId: sessionId,
      cardId: cardId,
      grade: Grade.again,
      at: at,
      elapsedMs: 3000,
    );
    expect((await db.select(db.reviewLogs).get()).length, 1);

    final before = await snap(); // 注意：这里取的是评分后的，仅用于调用签名
    await repo.undoLastReview(
      sessionId: sessionId,
      cardId: cardId,
      reviewedAt: at,
      snapshot: before,
      siblingCardIds: const [],
    );
    expect((await db.select(db.reviewLogs).get()).length, 0, reason: '日志必须被删掉');
  });

  test('撤销会解除兄弟卡的自动埋藏', () async {
    final at = now.add(const Duration(seconds: 3));
    final cardsBefore = await db.select(db.cards).get();
    final siblingId = cardsBefore.firstWhere((c) => c.id != cardId).id;

    await repo.submitReview(
      sessionId: sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: at,
      elapsedMs: 3000,
    );
    final siblingAfter = await (db.select(db.cards)
          ..where((t) => t.id.equals(siblingId)))
        .getSingle();
    expect(siblingAfter.buriedUntil, isNotNull, reason: '前置：兄弟卡被自动埋了');

    final before = await snap();
    await repo.undoLastReview(
      sessionId: sessionId,
      cardId: cardId,
      reviewedAt: at,
      snapshot: before,
      siblingCardIds: [siblingId],
    );
    final siblingRestored = await (db.select(db.cards)
          ..where((t) => t.id.equals(siblingId)))
        .getSingle();
    expect(siblingRestored.buriedUntil, isNull, reason: '撤销要一并解除埋藏');
  });

  test('只能撤销最后一次：旧时间戳被拒绝', () async {
    final at = now.add(const Duration(seconds: 3));
    await repo.submitReview(
      sessionId: sessionId,
      cardId: cardId,
      grade: Grade.good,
      at: at,
      elapsedMs: 3000,
    );
    final before = await snap();
    expect(
      () => repo.undoLastReview(
        sessionId: sessionId,
        cardId: cardId,
        reviewedAt: at.subtract(const Duration(minutes: 5)),
        snapshot: before,
        siblingCardIds: const [],
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('没有评分记录时撤销抛错', () async {
    final before = await snap();
    expect(
      () => repo.undoLastReview(
        sessionId: sessionId,
        cardId: cardId,
        reviewedAt: now,
        snapshot: before,
        siblingCardIds: const [],
      ),
      throwsA(isA<StateError>()),
    );
  });
}
