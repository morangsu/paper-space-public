import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:fsrs_dart/fsrs_dart.dart' as rs;
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs_optimizer.dart';

Future<int> _insertDeck(
  AppDatabase db,
  String name, {
  int? parentId,
  int createdAt = 0,
}) => db
    .into(db.decks)
    .insert(
      DecksCompanion.insert(
        name: name,
        parentId: Value(parentId),
        createdAt: createdAt,
      ),
    );

Future<int> _insertCard(
  AppDatabase db,
  int deckId, {
  int index = 0,
  int? deletedAt,
}) async {
  final noteId = await db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{}',
          source: '',
          createdAt: 0,
          updatedAt: 0,
          deletedAt: Value(deletedAt),
        ),
      );
  return db
      .into(db.cards)
      .insert(
        CardsCompanion.insert(
          noteId: noteId,
          deckId: deckId,
          ord: index,
          state: 0,
          due: 0,
          deletedAt: Value(deletedAt),
        ),
      );
}

ReviewLogsCompanion _log({
  int? cardId,
  required int grade,
  required int reviewedAt,
  required int stateBefore,
  double stabilityAfter = 1,
  double difficultyAfter = 5,
}) => ReviewLogsCompanion.insert(
  cardId: Value(cardId),
  grade: grade,
  reviewedAt: reviewedAt,
  reviewedLocalDate: '2026-01-01',
  fsrsVersion: '6',
  stateBefore: stateBefore,
  stateAfter: stateBefore == 0 ? 1 : stateBefore,
  elapsedMs: 1000,
  elapsedDays: 0,
  stabilityAfter: stabilityAfter,
  difficultyAfter: difficultyAfter,
);

int _stateOfPhase(rs.FsrsPhase? phase) => switch (phase) {
  null => 0,
  rs.FsrsPhase.learning => 1,
  rs.FsrsPhase.review => 2,
  rs.FsrsPhase.relearning => 3,
};

void main() {
  test('优化器服务：样本门槛、日志范围、已删除卡与孤儿日志过滤', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final parent = await _insertDeck(db, '父');
    final child = await _insertDeck(db, '子', parentId: parent);
    final other = await _insertDeck(db, '别的科目');

    final childCard = await _insertCard(db, child);
    final deletedCard = await _insertCard(db, child, deletedAt: 1);
    final otherCard = await _insertCard(db, other, index: 1);
    await db
        .into(db.reviewLogs)
        .insert(
          _log(cardId: childCard, grade: 3, reviewedAt: 1000, stateBefore: 0),
        );
    await db
        .into(db.reviewLogs)
        .insert(
          _log(cardId: childCard, grade: 3, reviewedAt: 1000, stateBefore: 0),
        );
    await db
        .into(db.reviewLogs)
        .insert(
          _log(cardId: deletedCard, grade: 3, reviewedAt: 1000, stateBefore: 0),
        );
    await db
        .into(db.reviewLogs)
        .insert(_log(cardId: null, grade: 3, reviewedAt: 1000, stateBefore: 0));
    await db
        .into(db.reviewLogs)
        .insert(
          _log(cardId: otherCard, grade: 3, reviewedAt: 1000, stateBefore: 0),
        );

    final service = FsrsOptimizerService(db);
    final now = DateTime.utc(2026, 6, 1);
    final parentResult = await service.analyze(
      deckId: parent,
      scopeIds: [parent, child],
      config: DeckConfig.defaults,
      now: now,
    );
    expect(parentResult.logCount, 2);
    expect(parentResult.cardCount, 1);
    expect(parentResult.itemCount, 0);
    expect(parentResult.status, FsrsOptimizerStatus.insufficient);
    expect(parentResult.canApply, isFalse);
    expect(parentResult.trainedParameters, isNull);
    expect(parentResult.preview, hasLength(4));
    expect(parentResult.preview.every((row) => row.trained == null), isTrue);
    expect(parentResult.message, contains('可用训练样本不足'));
    expect(parentResult.currentParameters, fsrs.defaultParameters);

    final otherResult = await service.analyze(
      deckId: other,
      scopeIds: [other],
      config: DeckConfig.defaults,
      now: now,
    );
    expect(otherResult.logCount, 1);
    expect(otherResult.cardCount, 1);
    expect(otherResult.itemCount, 0);
  });

  test('优化器服务：足够样本时训练并返回评估、预览与参数', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final deck = await _insertDeck(db, '优化测试');
    final cardIds = <int>[];
    const cards = 60;
    const perCard = 10;
    for (var i = 0; i < cards; i++) {
      cardIds.add(await _insertCard(db, deck, index: i));
    }
    final scheduler = rs.FsrsScheduler(
      model: rs.FsrsModel.defaults(rs.FsrsVersion.v6),
    );
    final random = Random(11);
    final start = DateTime.utc(2026, 1, 1);
    final logs = <ReviewLogsCompanion>[];
    for (var i = 0; i < cards; i++) {
      var card = rs.FsrsCard.create(id: cardIds[i], now: start);
      for (var step = 0; step < perCard; step++) {
        final rs.FsrsRating rating;
        final DateTime at;
        if (card is rs.FsrsActiveCard) {
          at = card.due.add(Duration(minutes: random.nextInt(180)));
          final p = rs.FsrsModel.defaults(rs.FsrsVersion.v6)
              .retrievability(card.memory, at.difference(card.lastReview));
          if (random.nextDouble() > p) {
            rating = rs.FsrsRating.again;
          } else {
            final roll = random.nextDouble();
            rating = roll < 0.1
                ? rs.FsrsRating.hard
                : roll < 0.85
                ? rs.FsrsRating.good
                : rs.FsrsRating.easy;
          }
        } else {
          at = start.add(Duration(days: i % 20));
          rating = random.nextDouble() < 0.7
              ? rs.FsrsRating.good
              : rs.FsrsRating.hard;
        }
        final result = scheduler.review(card, rating, now: at);
        final next = result.card;
        final active = next is rs.FsrsActiveCard ? next : null;
        logs.add(
          _log(
            cardId: cardIds[i],
            grade: rating.value,
            reviewedAt: at.millisecondsSinceEpoch,
            stateBefore: _stateOfPhase(result.log.phaseBefore),
            stabilityAfter: active?.memory.stability ?? 1,
            difficultyAfter: active?.memory.difficulty ?? 5,
          ),
        );
        card = next;
      }
    }
    await db.batch((batch) => batch.insertAll(db.reviewLogs, logs));

    final service = FsrsOptimizerService(db);
    final result = await service.analyze(
      deckId: deck,
      scopeIds: [deck],
      config: DeckConfig.defaults,
      now: DateTime.utc(2026, 6, 1),
    );
    expect(result.logCount, cards * perCard);
    expect(result.cardCount, cards);
    expect(result.itemCount, cards * (perCard - 1));
    expect(result.status, isNot(FsrsOptimizerStatus.insufficient));
    expect(result.trainedParameters, hasLength(21));
    expect(result.currentLogLoss, isNotNull);
    expect(result.trainedLogLoss, isNotNull);
    expect(result.improvement, isNotNull);
    expect(result.trainMs, isNotNull);
    expect(result.currentLogLoss!.isFinite, isTrue);
    expect(result.trainedLogLoss!.isFinite, isTrue);
    expect(result.canApply, result.status == FsrsOptimizerStatus.improved);
    expect(result.preview, hasLength(4));
    expect(result.preview.every((row) => row.trained != null), isTrue);
    expect((await db.select(db.decks).get()).single.configJson, '{}');
  });
}
