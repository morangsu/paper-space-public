import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 复习中断恢复（v3.15）。
///
/// 规则：**同一天内**可恢复，跨天作废。
///
/// 为什么跨天作废：隔天回来应该直接进新一天的复习——昨天的队列里那些卡
/// 今天可能已经不 due（用户可能在别的设备复习过），硬恢复等于给出过期队列；
/// 而且昨天的剩余额度对今天没有意义。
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

  Future<int> mkDeck() => db.into(db.decks).insert(
        DecksCompanion.insert(
          name: '甲',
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
            uid: Value('r-$i'),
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

  test('同一天内能恢复，且已评分的卡被剔除', () async {
    final d = await mkDeck();
    final c1 = await mkDue(d, 0);
    final c2 = await mkDue(d, 1);
    final c3 = await mkDue(d, 2);

    final s = await repo.startSession(deckId: d, now: now);
    expect(s, isNotNull);
    expect(s!.cardIds.length, 3);

    // 评掉第一张
    await repo.submitReview(
      sessionId: s.sessionId,
      cardId: c1,
      grade: Grade.good,
      at: now,
      elapsedMs: 1000,
    );

    final resume = await repo.resumableSession(deckId: d, now: now);
    expect(resume, isNotNull, reason: '同一天应当可恢复');
    expect(resume!.sessionId, s.sessionId);
    expect(resume.total, 3);
    expect(resume.remaining, 2, reason: '已评过的那张要剔除');
    expect(resume.cardIds.contains(c1), isFalse);
    expect(resume.cardIds.contains(c2), isTrue);
    expect(resume.cardIds.contains(c3), isTrue);
  });

  test('跨天不能恢复（应该进新一天）', () async {
    final d = await mkDeck();
    await mkDue(d, 0);
    final s = await repo.startSession(deckId: d, now: now);
    expect(s, isNotNull);

    final resume = await repo.resumableSession(deckId: d, now: tomorrow);
    expect(resume, isNull, reason: '昨天的会话不该被恢复');
  });

  test('全部评完就不算可恢复（避免给空队列）', () async {
    final d = await mkDeck();
    final c1 = await mkDue(d, 0);
    final s = await repo.startSession(deckId: d, now: now);
    await repo.submitReview(
      sessionId: s!.sessionId,
      cardId: c1,
      grade: Grade.good,
      at: now,
      elapsedMs: 1000,
    );

    final resume = await repo.resumableSession(deckId: d, now: now);
    expect(resume, isNull, reason: '做完了就不该再"恢复"');
  });

  test('没有会话时返回 null', () async {
    final d = await mkDeck();
    expect(await repo.resumableSession(deckId: d, now: now), isNull);
  });

  test('旧会话（队列为 NULL）不会被当成可恢复', () async {
    final d = await mkDeck();
    await mkDue(d, 0);
    final s = await repo.startSession(deckId: d, now: now);
    // 模拟升级前的旧行：队列列是 NULL。
    await db.customStatement(
      'UPDATE review_sessions SET card_ids_json = NULL WHERE id = ?',
      [s!.sessionId],
    );
    expect(await repo.resumableSession(deckId: d, now: now), isNull);
  });

  test('恢复后继续评，最终能正常结束', () async {
    final d = await mkDeck();
    final c1 = await mkDue(d, 0);
    final c2 = await mkDue(d, 1);
    final s = await repo.startSession(deckId: d, now: now);
    await repo.submitReview(
      sessionId: s!.sessionId,
      cardId: c1,
      grade: Grade.good,
      at: now,
      elapsedMs: 1000,
    );

    final resume = await repo.resumableSession(deckId: d, now: now);
    expect(resume!.remaining, 1);

    // 用恢复出来的会话继续评剩下的那张
    await repo.submitReview(
      sessionId: resume.sessionId,
      cardId: c2,
      grade: Grade.good,
      at: now.add(const Duration(seconds: 5)),
      elapsedMs: 5000,
    );
    await repo.finishSession(
      sessionId: resume.sessionId,
      now: now.add(const Duration(seconds: 6)),
    );

    expect(await repo.resumableSession(deckId: d, now: now), isNull);
  });
}
