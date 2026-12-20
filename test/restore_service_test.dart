import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/format.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';
import 'package:paper_space/features/settings/restore_service.dart';

Map<String, dynamic> _deck(int id, String name) => {
  'id': id,
  'name': name,
  'config_json': '{}',
  'parent_id': null,
  'deleted_at': null,
  'created_at': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
};

Map<String, dynamic> _note(int id, int deckId, String front, String back) => {
  'id': id,
  'deck_id': deckId,
  'model_type': 'basic',
  'fields_json': jsonEncode({'front': front, 'back': back}),
  'tags_json': '[]',
  'source': 'manual',
  'deleted_at': null,
  'created_at': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
  'updated_at': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
};

Map<String, dynamic> _card(int id, int noteId, int deckId) => {
  'id': id,
  'note_id': noteId,
  'deck_id': deckId,
  'ord': 0,
  'state': 2,
  'step_idx': 0,
  'stability': 12.5,
  'difficulty': 5.2,
  'fsrs_version': '6',
  'due': DateTime.utc(2026, 12, 2).millisecondsSinceEpoch,
  'last_review': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
  'reps': 3,
  'lapses': 0,
  'suspended': 0,
  'deleted_at': null,
};

Map<String, dynamic> _log(int id, int? cardId, String date) => {
  'id': id,
  'card_id': cardId,
  'grade': 3,
  'reviewed_at': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
  'reviewed_local_date': date,
  'fsrs_version': '6',
  'state_before': 1,
  'state_after': 2,
  'elapsed_ms': 900,
  'elapsed_days': 1.0,
  'scheduled_days': 3.0,
  'interval_before_ms': 86400000,
  'stability_after': 12.5,
  'difficulty_after': 5.2,
};

Map<String, dynamic> _counter(String date, int deckId, int newCount, int reviewCount) => {
  'date_local': date,
  'deck_id': deckId,
  'new_count': newCount,
  'review_count': reviewCount,
  'reserved_review': 9,
  'reserved_new': 9,
};

Map<String, dynamic> package({
  int formatVersion = 2,
  int schemaVersion = 1,
  bool withManifest = true,
  required List<Map<String, dynamic>> decks,
  required List<Map<String, dynamic>> notes,
  required List<Map<String, dynamic>> cards,
  required List<Map<String, dynamic>> logs,
  required List<Map<String, dynamic>> counters,
  List<Map<String, dynamic>> settings = const [],
}) => {
  'format': withManifest ? 'paper_space.backup' : 'paper_space.backup.v1',
  if (withManifest) 'format_version': formatVersion,
  'schema_version': schemaVersion,
  'exported_at': DateTime.utc(2026, 12, 11).toIso8601String(),
  'fsrs_engine': 'dart-fsrs 2.0.1 (FSRS-6)',
  if (withManifest)
    'manifest': {
      'app_version': '1.0.0+1',
      'tables': {'decks': decks.length, 'notes': notes.length, 'cards': cards.length},
    },
  'decks': decks,
  'notes': notes,
  'cards': cards,
  'review_logs': logs,
  'daily_counters': counters,
  'app_settings': settings,
};

void main() {
  late AppDatabase db;
  late RestoreService service;
  late DriftCardRepository cards;
  late DriftReviewRepository reviews;
  late int localDeckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    service = RestoreService(db);
    cards = DriftCardRepository(db);
    reviews = DriftReviewRepository(db);
    localDeckId = (await DriftDeckRepository(db).createDeck('英语 CET6')).id;
    await cards.createBasicCard(deckId: localDeckId, front: '本地题', back: '本地答');
  });

  tearDown(() async => db.close());

  test('预览不写库（dry-run）', () async {
    final json = package(
      decks: [_deck(1, '日语 N2')],
      notes: [_note(1, 1, '新しい題', '答え')],
      cards: [_card(1, 1, 1)],
      logs: [],
      counters: [],
    );
    final preview = await service.preview(json);
    expect(preview.decksNew, 1);
    expect(preview.notesAccepted, 1);
    final deckRows = await db.select(db.decks).get();
    expect(deckRows.length, 1); // 只有本地那个
    final cardRows = await db.select(db.cards).get();
    expect(cardRows.length, 1);
  });

  test('合并式恢复：同名科目合并 + ID 重映射 + 日志孤儿归档', () async {
    final json = package(
      decks: [_deck(1, '日语 N2'), _deck(2, '英语 CET6')],
      notes: [_note(1, 1, '新题', '新答'), _note(2, 2, '本地题', '本地答'), _note(3, 2, '另一题', '另一答')],
      cards: [_card(1, 1, 1), _card(2, 2, 2), _card(3, 3, 2)],
      logs: [_log(1, 1, '2026-12-01'), _log(2, 99, '2026-12-01'), _log(3, null, '2026-12-01')],
      counters: [],
    );
    final preview = await service.preview(json);
    expect(preview.decksNew, 1);
    expect(preview.decksMerged, 1);
    expect(preview.notesSkippedDuplicate, 1); // 「本地题/本地答」命中本地去重
    expect(preview.logsOrphaned, 1);

    final report = await service.apply(json);
    expect(report.decksNew, 1);
    expect(report.decksMerged, 1);
    expect(report.notesInserted, 2);
    expect(report.notesSkipped, 1);
    expect(report.cardsInserted, 2);
    expect(report.logsInserted, 3);
    expect(report.logsOrphaned, 1);

    final logs = await db.select(db.reviewLogs).get();
    // 3 条日志：1 条映射到新卡、1 条孤儿置 NULL、1 条本来就 NULL
    expect(logs.length, 3);
    expect(logs.where((l) => l.cardId == null).length, 2);
    final mapped = logs.where((l) => l.cardId != null).toList();
    expect(mapped.length, 1);
    final mappedCard = await cards.findCard(mapped.single.cardId!);
    expect(mappedCard?.front, '新题');
  });

  test('同日计数器取 max、历史行保留、预留归零（§10.2）', () async {
    final now = DateTime.now().toUtc();
    final today = localDateKey(now);
    await db.customStatement(
      'INSERT INTO daily_counters (date_local, deck_id, new_count, review_count, reserved_review, reserved_new) '
      'VALUES (?, ?, 3, 2, 1, 1)',
      [today, localDeckId],
    );

    final json = package(
      decks: [_deck(2, '英语 CET6')],
      notes: [],
      cards: [],
      logs: [],
      counters: [
        _counter(today, 2, 5, 9),
        _counter('2026-01-01', 2, 1, 1),
        _counter('2099-01-01', 2, 0, 0),
      ],
    );
    final report = await service.apply(json);
    expect(report.countersUpserted, 3);

    final todayRow = await db.customSelect(
      'SELECT * FROM daily_counters WHERE date_local = ? AND deck_id = ?',
      variables: [
        Variable.withString(today),
        Variable.withInt(localDeckId),
      ],
    ).getSingle();
    expect(todayRow.read<int>('new_count'), 5);
    expect(todayRow.read<int>('review_count'), 9);
    expect(todayRow.read<int>('reserved_review'), 0);

    final oldRow = await db.customSelect(
      "SELECT * FROM daily_counters WHERE date_local = '2026-01-01'",
    ).getSingle();
    expect(oldRow.read<int>('new_count'), 1);
    expect(oldRow.read<int>('reserved_review'), 0);
  });

  test('恢复前置：归还 active 会话预留（§10.1）', () async {
    final now = DateTime.now().toUtc();
    final session = await reviews.startSession(deckId: localDeckId, now: now);
    expect(session, isNotNull);

    final json = package(decks: [], notes: [], cards: [], logs: [], counters: []);
    await service.apply(json);

    final sessions = await db.select(db.reviewSessions).get();
    expect(sessions.single.status, 2);
    final quota = await reviews.quota(deckId: localDeckId, now: now);
    expect(quota.reservedReview, 0);
    expect(quota.reservedNew, 0);
  });

  test('v1 旧格式兼容并给出警告', () async {
    final json = package(
      withManifest: false,
      decks: [_deck(1, '旧格式科目')],
      notes: [_note(1, 1, 'q', 'a')],
      cards: [_card(1, 1, 1)],
      logs: [],
      counters: [],
    );
    final preview = await service.preview(json);
    expect(preview.manifest.isLegacy, isTrue);
    expect(preview.warnings.any((w) => w.contains('旧格式')), isTrue);
    final report = await service.apply(json);
    expect(report.notesInserted, 1);
  });

  test('更高版本或更高 schema 被拒绝', () async {
    final json = package(
      formatVersion: 99,
      decks: [],
      notes: [],
      cards: [],
      logs: [],
      counters: [],
    );
    await expectLater(service.preview(json), throwsA(isA<FormatException>()));

    final json2 = package(
      schemaVersion: 99,
      decks: [],
      notes: [],
      cards: [],
      logs: [],
      counters: [],
    );
    await expectLater(service.preview(json2), throwsA(isA<FormatException>()));
  });

  test('设置：不覆盖本地 UI 偏好，只补缺失键', () async {
    final now = DateTime.now().toUtc();
    await db.customStatement(
      "INSERT INTO app_settings (key, value) VALUES ('theme_mode', 'dark')",
    );
    final json = package(
      decks: [_deck(1, 'X')],
      notes: [],
      cards: [],
      logs: [],
      counters: [],
      settings: [
        {'key': 'theme_mode', 'value': 'light'},
        {'key': 'current_deck_id', 'value': '1'},
      ],
    );
    final report = await service.apply(json);
    expect(report.settingsApplied, 1);
    final theme = await db.customSelect(
      "SELECT value FROM app_settings WHERE key = 'theme_mode'",
    ).getSingle();
    expect(theme.read<String>('value'), 'dark');
    final current = await db.customSelect(
      "SELECT value FROM app_settings WHERE key = 'current_deck_id'",
    ).getSingle();
    final mappedDeck = int.parse(current.read<String>('value'));
    final deckRow = await db.customSelect('SELECT id FROM decks WHERE id = ?', variables: [Variable.withInt(mappedDeck)]).getSingle();
    expect(deckRow.read<int>('id'), mappedDeck);
    expect(now.year, greaterThan(2000));
  });

  test('恢复不导入被备份排除的凭据/本机同步/端点设置', () async {
    final json = package(
      decks: [],
      notes: [],
      cards: [],
      logs: [],
      counters: [],
      settings: [
        {'key': 'sync_webdav_password', 'value': 'hunter2'},
        {'key': 'sync_webdav_url', 'value': 'https://evil.example/dav/'},
        {'key': 'sync_webdav_user', 'value': 'attacker'},
        {'key': 'sync_device_id', 'value': 'attacker-device'},
        {'key': 'ai_cloud_base_url', 'value': 'https://evil.example/v1'},
      ],
    );
    final report = await service.apply(json);
    expect(report.settingsApplied, 0);
    final keys = (await db.select(db.appSettings).get())
        .map((row) => row.key)
        .toSet();
    expect(keys, isNot(contains('sync_webdav_password')));
    expect(keys, isNot(contains('sync_webdav_url')));
    expect(keys, isNot(contains('sync_webdav_user')));
    expect(keys, isNot(contains('sync_device_id')));
    expect(keys, isNot(contains('ai_cloud_base_url')));
  });

  test('填空笔记按展开文本去重：不同填空都保留，ord 与 model_type 透传', () async {
    final ms = DateTime.utc(2026, 12, 1).millisecondsSinceEpoch;
    Map<String, dynamic> clozeNote(int id, String text) => {
      'id': id,
      'deck_id': 1,
      'model_type': 'cloze',
      'fields_json': jsonEncode({'text': text}),
      'tags_json': '[]',
      'source': 'manual',
      'deleted_at': null,
      'created_at': ms,
      'updated_at': ms,
    };
    Map<String, dynamic> clozeCard(int id, int noteId) => {
      'id': id,
      'note_id': noteId,
      'deck_id': 1,
      'ord': 1,
      'state': 0,
      'step_idx': 0,
      'stability': 0.0,
      'difficulty': 0.0,
      'fsrs_version': null,
      'due': ms,
      'last_review': null,
      'reps': 0,
      'lapses': 0,
      'suspended': 0,
      'deleted_at': null,
    };
    final backup = package(
      decks: [_deck(1, '填空恢复')],
      notes: [clozeNote(11, '{{c1::甲}} 是 A'), clozeNote(12, '{{c1::乙}} 是 B')],
      cards: [clozeCard(21, 11), clozeCard(22, 12)],
      logs: const [],
      counters: const [],
    );

    final preview = await service.preview(backup);
    expect(preview.notesAccepted, 2);
    expect(preview.notesSkippedDuplicate, 0);
    expect(preview.cardsAccepted, 2);
  });
}
