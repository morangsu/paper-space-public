import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/format.dart';
import 'package:paper_space/features/cards/card_history_repository.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/review/fsrs.dart';

void main() {
  late AppDatabase db;
  late DriftCardRepository cards;
  late DriftCardHistoryRepository history;
  late int deckId;
  late int cardId;

  setUp(() async {
    db = AppDatabase.inMemory();
    cards = DriftCardRepository(db);
    history = DriftCardHistoryRepository(db, cards);
    deckId = (await DriftDeckRepository(db).createDeck('历史科目')).id;
    cardId = await cards.createBasicCard(deckId: deckId, front: '历史题', back: '答案');
  });

  tearDown(() async => db.close());

  Future<void> log({required int grade, required DateTime at, double scheduledDays = 0.7}) {
    return db.into(db.reviewLogs).insert(ReviewLogsCompanion.insert(
      cardId: Value(cardId),
      grade: grade,
      reviewedAt: at.millisecondsSinceEpoch,
      reviewedLocalDate: localDateKey(at),
      fsrsVersion: '6',
      stateBefore: 0,
      stateAfter: 1,
      elapsedMs: 8000,
      elapsedDays: 1,
      stabilityAfter: 2.5,
      difficultyAfter: 6.2,
      scheduledDays: Value(scheduledDays),
    ));
  }

  test('倒序时间线 + 汇总 + 遗忘率', () async {
    final now = DateTime.now().toUtc();
    await log(grade: 3, at: now.subtract(const Duration(days: 2)), scheduledDays: 0.5);
    await log(grade: 1, at: now.subtract(const Duration(days: 1)), scheduledDays: 0.01);
    await log(grade: 4, at: now, scheduledDays: 16);

    final result = (await history.load(cardId))!;
    expect(result.total, 3);
    expect(result.againCount, 1);
    expect(result.truncated, isFalse);
    expect(result.entries.length, 3);
    expect(result.entries.first.grade, Grade.easy);
    expect(result.entries.last.grade, Grade.good);
    expect(result.lapseRate, closeTo(1 / 3, 1e-9));
    expect(result.card.front, '历史题');
  });

  test('超过 200 条：只返回最近 200，truncated 为真', () async {
    final base = DateTime.now().toUtc().subtract(const Duration(days: 300));
    for (var i = 0; i < 202; i++) {
      await log(grade: 3, at: base.add(Duration(minutes: i)));
    }
    final result = (await history.load(cardId))!;
    expect(result.entries.length, 200);
    expect(result.total, 202);
    expect(result.truncated, isTrue);
    expect(result.entries.first.reviewedAt.isAfter(result.entries.last.reviewedAt), isTrue);
  });

  test('没有日志 / 卡片已删', () async {
    final empty = (await history.load(cardId))!;
    expect(empty.isEmpty, isTrue);
    expect(empty.lapseRate, isNull);
    expect(empty.entries, isEmpty);

    await cards.softDeleteCard(cardId);
    expect(await history.load(cardId), isNull);
  });
}