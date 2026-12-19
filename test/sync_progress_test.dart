import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/sync_crypto.dart';
import 'package:paper_space/features/sync/sync_merge_service.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_progress.dart';

Future<(int, int, int)> _seedLibrary(AppDatabase db, {int reps = 0}) async {
  final deckId = await db
      .into(db.decks)
      .insert(DecksCompanion.insert(name: '日语', createdAt: 1));
  final noteId = await db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{"front":"本机问","back":"本机答"}',
          source: 'seed',
          createdAt: 900,
          updatedAt: 1000,
          uid: const Value('uid-local'),
        ),
      );
  final cardId = await db
      .into(db.cards)
      .insert(
        CardsCompanion.insert(
          noteId: noteId,
          deckId: deckId,
          ord: 0,
          state: 2,
          due: 100,
          reps: Value(reps),
          lastReview: Value(reps > 0 ? 100 : null),
          embedding: Value(Uint8List.fromList([1, 2, 3, 4])),
          embeddingModelVersion: const Value('test-model'),
        ),
      );
  return (deckId, noteId, cardId);
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  test('进度包不含正文、向量和 AI 数据，按键序列化', () async {
    final (deckId, noteId, cardId) = await _seedLibrary(db);
    await db
        .into(db.reviewLogs)
        .insert(
          ReviewLogsCompanion.insert(
            cardId: Value(cardId),
            grade: 3,
            reviewedAt: 1234,
            reviewedLocalDate: '2026-12-16',
            fsrsVersion: '6',
            stateBefore: 2,
            stateAfter: 2,
            elapsedMs: 1000,
            elapsedDays: 0,
            stabilityAfter: 5,
            difficultyAfter: 5,
          ),
        );
    final pkg = await buildProgressPackage(db, now: DateTime.utc(2026, 12, 16));
    expect(pkg['format'], progressFormat);
    expect(pkg['format_version'], progressFormatVersion);
    final raw = jsonEncode(pkg);
    expect(raw, isNot(contains('fields_json')));
    expect(raw, isNot(contains('embedding')));
    expect(raw, isNot(contains('ai_sessions')));
    expect(raw, isNot(contains('app_settings')));
    expect((pkg['decks'] as List).single['id'], deckId);
    expect((pkg['notes'] as List).single['id'], noteId);
    expect((pkg['cards'] as List).single['reps'], 0);
    expect((pkg['cards'] as List).single.containsKey('embedding'), isFalse);
  });

  test('仅进度合并：只更新已有卡片的复习状态，正文和向量不动', () async {
    final (deckId, noteId, cardId) = await _seedLibrary(db);
    final pkg = await buildProgressPackage(db);
    // 模拟对端复习到 reps=3，并改了对端自己的正文（不应被本机合并带进来）。
    final remote = jsonDecode(jsonEncode(pkg)) as Map<String, dynamic>;
    final remoteCard = (remote['cards'] as List).single as Map<String, dynamic>;
    remoteCard['reps'] = 3;
    remoteCard['last_review'] = 2000;
    remoteCard['state'] = 2;
    remoteCard['due'] = 3000;
    remoteCard['stability'] = 7.5;
    final remoteNote = (remote['notes'] as List).single as Map<String, dynamic>;
    remoteNote['fields_json'] = '{"front":"对端改","back":"对端改"}';
    remoteNote['updated_at'] = 999999;

    final report = await SyncMergeService(db).merge(remote);
    expect(report.cardsUpdated, 1);
    expect(report.notesAdded, 0);
    expect(report.notesUpdated, 0);
    expect(report.cardsAdded, 0);
    final card = await db.select(db.cards).getSingle();
    expect(card.id, cardId);
    expect(card.reps, 3);
    expect(card.due, 3000);
    expect(card.stability, 7.5);
    expect(card.embedding, isNotNull);
    expect(card.embeddingModelVersion, 'test-model');
    final note = await db.select(db.notes).getSingle();
    expect(note.id, noteId);
    expect(note.deckId, deckId);
    expect(note.fieldsJson, contains('本机问'));
  });

  test('仅进度合并：本机没有的卡片跳过并报告，不创建笔记或卡片', () async {
    final (_, _, _) = await _seedLibrary(db);
    final pkg = await buildProgressPackage(db);
    final remote = jsonDecode(jsonEncode(pkg)) as Map<String, dynamic>;
    // 换掉 uid，模拟对端多了一张本机没有的卡。
    final remoteNote = (remote['notes'] as List).single as Map<String, dynamic>;
    remoteNote['uid'] = 'uid-missing';
    final report = await SyncMergeService(db).merge(remote);
    expect(report.cardsUpdated, 0);
    expect(report.cardsMissing, 1);
    expect(report.warnings.any((w) => w.contains('跳过')), isTrue);
    expect((await db.select(db.notes).get()).length, 1);
    expect((await db.select(db.cards).get()).length, 1);
  });

  test('仅进度合并：进度较旧不覆盖，日志去重，缺失日志跳过', () async {
    final (_, _, cardId) = await _seedLibrary(db, reps: 5);
    await db
        .into(db.reviewLogs)
        .insert(
          ReviewLogsCompanion.insert(
            cardId: Value(cardId),
            grade: 3,
            reviewedAt: 1000,
            reviewedLocalDate: '2026-12-15',
            fsrsVersion: '6',
            stateBefore: 2,
            stateAfter: 2,
            elapsedMs: 1000,
            elapsedDays: 0,
            stabilityAfter: 5,
            difficultyAfter: 5,
          ),
        );
    final pkg = await buildProgressPackage(db);
    final remote = jsonDecode(jsonEncode(pkg)) as Map<String, dynamic>;
    final remoteCard = (remote['cards'] as List).single as Map<String, dynamic>;
    remoteCard['reps'] = 1;
    remoteCard['last_review'] = 500;
    (remote['review_logs'] as List).add({
      'card_id': 99,
      'grade': 3,
      'reviewed_at': 2000,
      'reviewed_local_date': '2026-12-16',
      'fsrs_version': '6',
      'state_before': 2,
      'state_after': 2,
      'elapsed_ms': 1000,
      'elapsed_days': 0,
      'stability_after': 5,
      'difficulty_after': 5,
    });
    final report = await SyncMergeService(db).merge(remote);
    expect(report.cardsUpdated, 0);
    expect(report.logsAdded, 0);
    expect(report.logsSkipped, 1);
    expect((await db.select(db.cards).getSingle()).reps, 5);
    expect((await db.select(db.reviewLogs).get()).length, 1);
  });

  test('进度包更新版本被拒绝，完整包不能冒充进度包', () async {
    final bad = <String, dynamic>{
      'format': progressFormat,
      'format_version': progressFormatVersion + 1,
      'schema_version': 8,
    };
    await expectLater(
      SyncMergeService(db).merge(bad),
      throwsA(isA<FormatException>()),
    );
  });

  test('进度包不打包孤儿日志，合并旧包时也不把孤儿日志算进跳过数', () async {
    final (_, _, cardId) = await _seedLibrary(db);
    await db.into(db.reviewLogs).insert(
      ReviewLogsCompanion.insert(
        cardId: Value(cardId),
        grade: 3,
        reviewedAt: 1000,
        reviewedLocalDate: '2026-12-15',
        fsrsVersion: '6',
        stateBefore: 2,
        stateAfter: 2,
        elapsedMs: 1000,
        elapsedDays: 0,
        stabilityAfter: 5,
        difficultyAfter: 5,
      ),
    );
    // 孤儿日志：卡片删进回收站后 card_id 被置 NULL。
    await db.into(db.reviewLogs).insert(
      ReviewLogsCompanion.insert(
        cardId: const Value(null),
        grade: 4,
        reviewedAt: 2000,
        reviewedLocalDate: '2026-12-15',
        fsrsVersion: '6',
        stateBefore: 2,
        stateAfter: 2,
        elapsedMs: 500,
        elapsedDays: 0,
        stabilityAfter: 5,
        difficultyAfter: 5,
      ),
    );
    final pkg = await buildProgressPackage(db);
    final logs = (pkg['review_logs'] as List).cast<Map<String, dynamic>>();
    expect(logs.length, 1);
    expect(logs.single['card_id'], cardId);
    expect(logs.every((row) => row['card_id'] != null), isTrue);

    // 旧版对端包：仍带一条 card_id 为 NULL 的孤儿日志，合并时静默忽略。
    final legacy = jsonDecode(jsonEncode(pkg)) as Map<String, dynamic>;
    (legacy['review_logs'] as List).add({
      'card_id': null,
      'grade': 4,
      'reviewed_at': 3000,
      'reviewed_local_date': '2026-12-15',
      'fsrs_version': '6',
      'state_before': 2,
      'state_after': 2,
      'elapsed_ms': 500,
      'elapsed_days': 0,
      'stability_after': 5,
      'difficulty_after': 5,
    });
    final report = await SyncMergeService(db).merge(legacy);
    expect(report.logsSkipped, 0);
    expect(report.logsAdded, 0);
    expect(report.cardsMissing, 0);
    expect(report.warnings, isEmpty);
  });

  test('信封 scope 随 JSON 往返，旧包默认 full', () async {
    final env = await sealSyncPayload(
      passphrase: 'secret123',
      payload: utf8.encode('{}'),
      deviceId: 'd1',
      deviceName: '手机',
      exportedAt: DateTime.utc(2026, 12, 16),
      rowCounts: const {'cards': 1},
      schemaVersion: 8,
      scope: syncScopeProgress,
      kdf: const SyncKdfParams.pbkdf2(iterations: 1000),
    );
    final restored = decodeSyncEnvelope(encodeSyncEnvelope(env));
    expect(restored.scope, syncScopeProgress);
    expect(restored.version, progressEnvelopeVersion);
    final legacy = Map<String, dynamic>.from(env.toJson())..remove('scope');
    expect(SyncEnvelope.parse(legacy).scope, syncScopeFull);
  });
}
