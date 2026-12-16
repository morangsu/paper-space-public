import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/sync_merge_service.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/settings/export_service.dart';

Map<String, dynamic> package({
  List<Map<String, dynamic>> decks = const [],
  List<Map<String, dynamic>> notes = const [],
  List<Map<String, dynamic>> cards = const [],
  List<Map<String, dynamic>> logs = const [],
  List<Map<String, dynamic>> counters = const [],
}) =>
    <String, dynamic>{
      'format': 'paper_space.backup',
      'format_version': 2,
      'schema_version': syncFormatVersion + 2,
      'exported_at': DateTime.utc(2026, 12, 12).toIso8601String(),
      'manifest': {
        'tables': {
          'decks': decks.length,
          'notes': notes.length,
          'cards': cards.length,
          'review_logs': logs.length,
          'daily_counters': counters.length,
        },
      },
      'decks': decks,
      'notes': notes,
      'cards': cards,
      'review_logs': logs,
      'daily_counters': counters,
    };

Map<String, dynamic> noteRow({
  int id = 1,
  int deckId = 1,
  String? uid = 'uid-1',
  String front = '问',
  String back = '答',
  int updatedAt = 1000,
  int? deletedAt,
}) =>
    {
      'id': id,
      'deck_id': deckId,
      'model_type': 'basic',
      'fields_json': '{"front":"$front","back":"$back"}',
      'tags_json': '[]',
      'source': 'peer',
      'uid': uid,
      'deleted_at': deletedAt,
      'created_at': 900,
      'updated_at': updatedAt,
    };

Map<String, dynamic> cardRow({
  int id = 1,
  int noteId = 1,
  int deckId = 1,
  int ord = 0,
  int reps = 0,
  int? lastReview,
  int due = 5000,
  int? deletedAt,
}) =>
    {
      'id': id,
      'note_id': noteId,
      'deck_id': deckId,
      'ord': ord,
      'state': 2,
      'step_idx': 0,
      'stability': 5.0,
      'difficulty': 5.0,
      'fsrs_version': '6',
      'due': due,
      'last_review': lastReview,
      'reps': reps,
      'lapses': 0,
      'suspended': 0,
      'buried_until': null,
      'leech': 0,
      'deleted_at': deletedAt,
    };

Map<String, dynamic> logRow({int cardId = 1, int reviewedAt = 1000, int grade = 3}) => {
      'card_id': cardId,
      'grade': grade,
      'reviewed_at': reviewedAt,
      'reviewed_local_date': '2026-12-12',
      'fsrs_version': '6',
      'state_before': 1,
      'state_after': 2,
      'elapsed_ms': 1200,
      'elapsed_days': 0.0,
      'stability_after': 5.0,
      'difficulty_after': 5.0,
    };

Future<int> seedNote(AppDatabase db, {String name = '日语', int? deckId}) async {
  final id = deckId ??
      await db.into(db.decks).insert(DecksCompanion.insert(name: name, createdAt: 1));
  await db.into(db.notes).insert(
        NotesCompanion.insert(
          deckId: id,
          modelType: 'basic',
          fieldsJson: '{"front":"本机问","back":"本机答"}',
          source: 'seed',
          createdAt: 900,
          updatedAt: 1000,
          uid: const Value('uid-local'),
        ),
      );
  return id;
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  test('新笔记与卡片进来，uid 原样保留', () async {
    final service = SyncMergeService(db);
    final report = await service.merge(
      package(
        decks: [
          {'id': 1, 'name': '英语', 'config_json': '{}', 'created_at': 1},
        ],
        notes: [noteRow(id: 1, uid: 'uid-remote', front: 'remote Q', back: 'remote A')],
        cards: [cardRow(id: 1, noteId: 1, reps: 3)],
      ),
    );
    expect(report.notesAdded, 1);
    expect(report.cardsAdded, 1);
    final notes = await db.select(db.notes).get();
    expect(notes.single.uid, 'uid-remote');
    expect(notes.single.fieldsJson, contains('remote Q'));
    final cards = await db.select(db.cards).get();
    expect(cards.single.reps, 3);
  });

  test('同名科目合并，保留本机参数', () async {
    final deckId = await db.into(db.decks).insert(
      DecksCompanion.insert(name: '日语', configJson: const Value('{"desiredRetention":0.9}'), createdAt: 1),
    );
    final report = await SyncMergeService(db).merge(
      package(decks: [
        {'id': 7, 'name': '日语', 'config_json': '{"desiredRetention":0.8}', 'created_at': 1},
      ], notes: [noteRow(id: 1, deckId: 7)]),
    );
    expect(report.decksAdded, 0);
    expect(report.warnings.any((w) => w.contains('同名科目')), isTrue);
    final deck = await (db.select(db.decks)..where((d) => d.id.equals(deckId))).getSingle();
    expect(deck.configJson, contains('0.9'));
    expect((await db.select(db.notes).get()).single.deckId, deckId);
  });

  test('对端更旧 → 保留本机内容', () async {
    final deckId = await seedNote(db);
    final report = await SyncMergeService(db).merge(
      package(
        decks: [
          {'id': 1, 'name': '日语', 'config_json': '{}', 'created_at': 1},
        ],
        notes: [noteRow(id: 1, uid: 'uid-local', front: '远端旧', back: '远端旧', updatedAt: 500)],
        cards: [cardRow(noteId: 1, deckId: 1)],
      ),
    );
    expect(report.notesKept, 1);
    expect(report.notesUpdated, 0);
    final note = await db.select(db.notes).getSingle();
    expect(note.deckId, deckId);
    expect(note.fieldsJson, contains('本机问'));
  });

  test('对端更新更晚 → 覆盖文案并标记向量过期', () async {
    final deckId = await seedNote(db);
    final noteId = (await db.select(db.notes).getSingle()).id;
    await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 2,
            due: 5000,
            embeddingModelVersion: const Value('bge-small-zh-int8@1'),
          ),
        );
    final report = await SyncMergeService(db).merge(
      package(
        decks: [
          {'id': 1, 'name': '日语', 'config_json': '{}', 'created_at': 1},
        ],
        notes: [noteRow(id: 1, uid: 'uid-local', front: '远端新', back: '远端新', updatedAt: 2000)],
      ),
    );
    expect(report.notesUpdated, 1);
    expect((await db.select(db.notes).getSingle()).fieldsJson, contains('远端新'));
    final card = await db.select(db.cards).getSingle();
    expect(card.embeddingModelVersion, isNull, reason: '合并更新正文后旧向量必须作废');
  });

  test('FSRS 取复习次数多的一侧', () async {
    final deckId = await seedNote(db);
    final noteId = (await db.select(db.notes).getSingle()).id;
    await db.into(db.cards).insert(
      CardsCompanion.insert(noteId: noteId, deckId: deckId, ord: 0, state: 2, due: 100, reps: const Value(1), lastReview: const Value(100)),
    );
    final report = await SyncMergeService(db).merge(
      package(
        decks: [
          {'id': 1, 'name': '日语', 'config_json': '{}', 'created_at': 1},
        ],
        notes: [noteRow(id: 1, uid: 'uid-local', updatedAt: 900)],
        cards: [cardRow(noteId: 1, deckId: 1, reps: 9, lastReview: 900, due: 900)],
      ),
    );
    expect(report.cardsAdded, 0);
    final card = await db.select(db.cards).getSingle();
    expect(card.reps, 9);
    expect(card.due, 900);
  });

  test('对端删除更新 → 软删笔记与卡片', () async {
    final deckId = await seedNote(db);
    final noteId = (await db.select(db.notes).getSingle()).id;
    await db.into(db.cards).insert(
      CardsCompanion.insert(noteId: noteId, deckId: deckId, ord: 0, state: 2, due: 100),
    );
    final report = await SyncMergeService(db).merge(
      package(
        decks: [
          {'id': 1, 'name': '日语', 'config_json': '{}', 'created_at': 1},
        ],
        notes: [noteRow(id: 1, uid: 'uid-local', updatedAt: 2000, deletedAt: 2000)],
        cards: [cardRow(noteId: 1, deckId: 1, deletedAt: 2000, lastReview: 100)],
      ),
    );
    expect(report.notesRemoved, 1);
    expect((await db.select(db.notes).getSingle()).deletedAt, 2000);
    expect((await db.select(db.cards).getSingle()).deletedAt, 2000);
  });

  test('日志按 (卡片, 时间, 档位) 去重', () async {
    final deckId = await seedNote(db);
    final noteId = (await db.select(db.notes).getSingle()).id;
    final cardId = await db.into(db.cards).insert(
      CardsCompanion.insert(noteId: noteId, deckId: deckId, ord: 0, state: 2, due: 100),
    );
    await db.into(db.reviewLogs).insert(
      ReviewLogsCompanion.insert(
        cardId: Value(cardId),
        grade: 3,
        reviewedAt: 1000,
        reviewedLocalDate: '2026-12-12',
        fsrsVersion: '6',
        stateBefore: 1,
        stateAfter: 2,
        elapsedMs: 0,
        elapsedDays: 0,
        stabilityAfter: 5,
        difficultyAfter: 5,
      ),
    );
    final report = await SyncMergeService(db).merge(
      package(
        decks: [
          {'id': 1, 'name': '日语', 'config_json': '{}', 'created_at': 1},
        ],
        notes: [noteRow(id: 1, uid: 'uid-local')],
        cards: [cardRow(noteId: 1, deckId: 1)],
        logs: [logRow(cardId: 1, reviewedAt: 1000, grade: 3), logRow(cardId: 1, reviewedAt: 2000, grade: 1)],
      ),
    );
    expect(report.logsAdded, 1);
    expect((await db.select(db.reviewLogs).get()).length, 2);
  });

  test('计数器同日按 max 合并', () async {
    final deckId = await seedNote(db);
    await db.customStatement(
      'INSERT INTO daily_counters (date_local, deck_id, new_count, review_count, reserved_review, reserved_new) '
      'VALUES (?, ?, ?, ?, 0, 2)',
      ['2026-12-12', deckId, 3, 40],
    );
    await SyncMergeService(db).merge(
      package(
        decks: [
          {'id': 1, 'name': '日语', 'config_json': '{}', 'created_at': 1},
        ],
        counters: [
          {'date_local': '2026-12-12', 'deck_id': 1, 'new_count': 5, 'review_count': 10},
        ],
      ),
    );
    final row = await db.customSelect('SELECT new_count, review_count, reserved_new FROM daily_counters').getSingle();
    expect(row.read<int>('new_count'), 5);
    expect(row.read<int>('review_count'), 40);
    expect(row.read<int>('reserved_new'), 0);
  });

  test('导出包能被合并服务吃下（结构与真实导出一致）', () async {
    final deckId = await seedNote(db);
    final pkg = await ExportService(db).buildPackage();
    final report = await SyncMergeService(db).merge(pkg);
    expect(deckId, greaterThan(0));
    expect(report.notesAdded, 0);
    expect((await db.select(db.notes).get()).length, 1);
  });
}
