import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/settings/backup_models.dart';
import 'package:paper_space/features/settings/export_service.dart';
import 'package:paper_space/features/settings/restore_service.dart';

Future<int> _seedDeck(AppDatabase db) async {
  return db
      .into(db.decks)
      .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  group('备份格式版本号', () {
    test('备份 format 是 5、schema 跟着数据库走', () async {
      final pkg = await ExportService(db).buildPackage();
      // format 5（v3.8）：cards 表多一列 starred（收藏）。旧包缺这列 → 恢复时取 0。
      expect(pkg['format_version'], 5);
      expect(backupFormatVersion, 5);
      // schema 不写死数字：每加一版都要改测试的话，这条断言很快就会变成
      // 「改一下让它过」的摆设。真正要守的是**跟着数据库走**（下一条测试）。
      expect(pkg['schema_version'], db.schemaVersion);
      expect(backupSchemaVersion, db.schemaVersion);
    });

    test('schema 不低于数据库 schema（防再次漂移）', () async {
      expect(backupSchemaVersion, db.schemaVersion);
    });
  });

  group('敏感设置不进备份', () {
    test('WebDAV 密码/地址/账号绝不进备份', () async {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'sync_webdav_password',
              value: 'hunter2',
            ),
          );
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(key: 'sync_webdav_user', value: 'me'),
          );
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'sync_webdav_url',
              value: 'https://dav.example.com/dav/',
            ),
          );
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: 'ai_cloud_base_url',
              value: 'https://evil.example/v1',
            ),
          );

      final pkg = await ExportService(db).buildPackage();
      final settings = (pkg['app_settings'] as List)
          .cast<Map<String, dynamic>>();
      final keys = settings.map((r) => r['key']).toSet();

      expect(keys, isNot(contains('sync_webdav_password')));
      expect(keys, isNot(contains('sync_webdav_user')));
      expect(keys, isNot(contains('sync_webdav_url')));
      expect(keys, isNot(contains('ai_cloud_base_url')));
      expect(settings.toString(), isNot(contains('hunter2')));
      expect(settings.toString(), isNot(contains('evil.example')));
    });

    test('deviceId 与同步状态不进备份（避免新机撞号）', () async {
      for (final key in ['sync_device_id', 'sync_device_name', 'sync_last_at', 'sync_last_peer', 'sync_scope']) {
        await db
            .into(db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(key: key, value: 'x'),
            );
      }
      final pkg = await ExportService(db).buildPackage();
      final keys = (pkg['app_settings'] as List)
          .cast<Map<String, dynamic>>()
          .map((r) => r['key'])
          .toSet();
      expect(keys, isNot(contains('sync_device_id')));
      expect(keys, isNot(contains('sync_device_name')));
      expect(keys, isNot(contains('sync_last_at')));
      expect(keys, isNot(contains('sync_last_peer')));
      expect(keys, isNot(contains('sync_scope')));
    });

    test('普通设置照常导出', () async {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(key: 'start_page', value: 'library'),
          );
      final pkg = await ExportService(db).buildPackage();
      final keys = (pkg['app_settings'] as List)
          .cast<Map<String, dynamic>>()
          .map((r) => r['key'])
          .toSet();
      expect(keys, contains('start_page'));
    });
  });

  group('AI 数据往返', () {
    test('导出包含 AI 四张表', () async {
      await _seedDeck(db);
      final repo = DriftAiRepository(db);
      final session = await repo.createSession(title: '解释这张卡');
      await repo.appendMessage(
        sessionId: session.id,
        role: AiRole.user,
        content: '这是什么',
      );
      await repo.addMemory(
        scope: AiMemoryScope.global,
        title: '我的水平',
        content: 'N2 水平',
      );
      await repo.addDraft(front: 'F', back: 'B', deckId: 1);

      final pkg = await ExportService(db).buildPackage();
      expect((pkg['ai_sessions'] as List), hasLength(1));
      expect((pkg['ai_messages'] as List), hasLength(1));
      expect((pkg['ai_memories'] as List), hasLength(1));
      expect((pkg['ai_drafts'] as List), hasLength(1));

      final tables = (pkg['manifest'] as Map)['tables'] as Map;
      expect(tables['ai_sessions'], 1);
      expect(tables['ai_drafts'], 1);
    });

    test('导出→恢复到空库后 AI 数据完整回来', () async {
      await _seedDeck(db);
      final repo = DriftAiRepository(db);
      final session = await repo.createSession(title: '会话 A');
      await repo.appendMessage(
        sessionId: session.id,
        role: AiRole.user,
        content: '问题一',
      );
      await repo.appendMessage(
        sessionId: session.id,
        role: AiRole.assistant,
        content: '回答一',
      );
      await repo.addMemory(
        scope: AiMemoryScope.global,
        title: '偏好',
        content: '简短回答',
      );
      await repo.addMemory(
        scope: AiMemoryScope.session,
        sessionId: session.id,
        title: '本会话',
        content: '只讲语法',
      );

      final pkg = await ExportService(db).buildPackage();

      final target = AppDatabase.inMemory();
      addTearDown(() async => target.close());
      final report = await RestoreService(target).apply(pkg);

      expect(report.aiSessionsInserted, 1);
      expect(report.aiMessagesInserted, 2);
      expect(report.aiMemoriesInserted, 2);

      final restored = DriftAiRepository(target);
      final sessions = await restored.listSessions();
      expect(sessions, hasLength(1));
      expect(sessions.first.title, '会话 A');
      final messages = await restored.listMessages(sessions.first.id);
      expect(messages.map((m) => m.content), ['问题一', '回答一']);

      final globalMemories = await restored.listMemories();
      expect(globalMemories, hasLength(1));
      final sessionMemories = await restored.listMemories(
        sessionId: sessions.first.id,
      );
      expect(sessionMemories, hasLength(2)); // 全局 + 会话
    });

    test('同一份备份恢复两次，会话不会翻倍', () async {
      await _seedDeck(db);
      final repo = DriftAiRepository(db);
      final session = await repo.createSession(title: '会话 A');
      await repo.appendMessage(
        sessionId: session.id,
        role: AiRole.user,
        content: '问题',
      );
      final pkg = await ExportService(db).buildPackage();

      final target = AppDatabase.inMemory();
      addTearDown(() async => target.close());
      final service = RestoreService(target);
      await service.apply(pkg);
      final second = await service.apply(pkg);

      expect(second.aiSessionsInserted, 0);
      expect(second.aiSessionsSkipped, 1);
      final sessions = await DriftAiRepository(target).listSessions();
      expect(sessions, hasLength(1));
    });

    test('草稿的结算标记随卡片映射改写（不会指向别人的卡）', () async {
      await _seedDeck(db);
      final repo = DriftAiRepository(db);
      // 源库建一张卡，并让草稿记住它。
      final cardId = await db
          .into(db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: (await db
                  .into(db.notes)
                  .insert(
                    NotesCompanion.insert(
                      deckId: 1,
                      modelType: 'basic',
                      fieldsJson: '{"front":"F","back":"B"}',
                      source: 'manual',
                      createdAt: 1000,
                      updatedAt: 1000,
                    ),
                  )),
              deckId: 1,
              ord: 0,
              state: 0,
              due: 1000,
            ),
          );
      final draft = await repo.addDraft(front: 'F', back: 'B', deckId: 1);
      await repo.markDraftImported(draft.id, cardId);

      final pkg = await ExportService(db).buildPackage();
      final target = AppDatabase.inMemory();
      addTearDown(() async => target.close());
      await RestoreService(target).apply(pkg);

      final drafts = await DriftAiRepository(target)
          .listDrafts(onlyPending: false);
      expect(drafts, hasLength(1));
      // 目标库里新卡的 id 与源库不同，但必须指向真实存在的那张。
      final importedId = drafts.first.importedCardId;
      expect(importedId, isNotNull);
      final restoredCard = await target
          .customSelect(
            'SELECT id FROM cards WHERE id = ?',
            variables: [Variable.withInt(importedId!)],
          )
          .getSingleOrNull();
      expect(restoredCard, isNotNull);
    });
  });

  group('草稿卡型随备份保真', () {
    test('填空与选择题草稿恢复后仍是原卡型', () async {
      await _seedDeck(db);
      final repo = DriftAiRepository(db);
      await repo.addDraft(
        front: '駅へ行きます',
        back: '',
        modelType: NoteModelType.cloze,
        fields: {'text': '駅{{c1::へ}}行きます。'},
      );
      await repo.addDraft(
        front: '哪个是供能细胞器？',
        back: '',
        modelType: NoteModelType.choice,
        fields: {
          'question': '哪个是供能细胞器？',
          'options': ['线粒体', '核糖体'],
          'answer': 1,
        },
      );

      final pkg = await ExportService(db).buildPackage();
      final target = AppDatabase.inMemory();
      addTearDown(() async => target.close());
      await RestoreService(target).apply(pkg);

      final drafts = await DriftAiRepository(target).listDrafts();
      expect(drafts, hasLength(2));
      final cloze = drafts.firstWhere(
        (d) => d.modelType == NoteModelType.cloze,
      );
      expect(cloze.clozeText, '駅{{c1::へ}}行きます。');
      final choice = drafts.firstWhere(
        (d) => d.modelType == NoteModelType.choice,
      );
      expect(choice.choiceQuestion, '哪个是供能细胞器？');
      expect(choice.choiceOptions, ['线粒体', '核糖体']);
      expect(choice.choiceAnswer, 1);
    });
  });

  group('旧包仍可恢复', () {
    test('format 2 / schema 3 的老包没有 AI 表也能恢复', () async {
      final legacy = <String, dynamic>{
        'format': 'paper_space.backup',
        'format_version': 2,
        'schema_version': 3,
        'exported_at': '2026-01-01T00:00:00Z',
        'manifest': {
          'app_version': '1.0.0+1',
          'tables': {'decks': 1, 'notes': 0, 'cards': 0},
        },
        'decks': [
          {
            'id': 1,
            'name': '老科目',
            'config_json': '{}',
            'created_at': 500,
            'deleted_at': null,
          },
        ],
        'notes': <Map<String, dynamic>>[],
        'cards': <Map<String, dynamic>>[],
        'review_logs': <Map<String, dynamic>>[],
        'daily_counters': <Map<String, dynamic>>[],
        'app_settings': <Map<String, dynamic>>[],
      };

      final report = await RestoreService(db).apply(legacy);
      expect(report.decksNew, 1);
      expect(report.aiSessionsInserted, 0);
      expect(report.aiMessagesInserted, 0);
    });
  });
}
