import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/folder_sync_provider.dart';
import 'package:paper_space/features/sync/sync_crypto.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_service.dart';
import 'package:paper_space/features/sync/sync_settings.dart';

Future<void> _seed(
  AppDatabase db, {
  required String front,
  int reps = 0,
}) async {
  final deckId = await db
      .into(db.decks)
      .insert(DecksCompanion.insert(name: '日语', createdAt: 1));
  final noteId = await db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{"front":"$front","back":"答"}',
          source: 'seed',
          createdAt: 900,
          updatedAt: 1000,
          uid: const Value('uid-dual'),
        ),
      );
  await db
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
          embedding: Value(Uint8List.fromList([9, 8, 7])),
          embeddingModelVersion: const Value('test-model'),
        ),
      );
}

void main() {
  late Directory tmp;
  late AppDatabase a;
  late AppDatabase b;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('paper_sync_progress_');
    a = AppDatabase.inMemory();
    b = AppDatabase.inMemory();
  });
  tearDown(() async {
    await a.close();
    await b.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  FolderSyncProvider provider() => FolderSyncProvider(directoryPath: tmp.path);

  test('同步范围默认完整；保存仅进度后读回 progress', () async {
    final repo = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    expect((await repo.load()).scope, syncScopeFull);
    await repo.saveScope(syncScopeProgress);
    expect((await repo.load()).scope, syncScopeProgress);
    await repo.saveScope('bogus');
    expect((await repo.load()).scope, syncScopeFull);
  });

  test('设备名缺失时按设备 ID 补默认名，已有名字不被覆盖', () async {
    final repo = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    final id = await repo.ensureDeviceId();
    final first = await repo.load();
    expect(first.deviceName, SyncSettingsRepository.defaultDeviceNameFor(id));
    expect(first.deviceName, startsWith('设备-'));
    expect(first.deviceName, isNot('本机'));

    await repo.saveDeviceName('我的平板');
    await repo.ensureDeviceId();
    expect((await repo.load()).deviceName, '我的平板');

    // 清空名称时回到基于 ID 的默认名，而不是所有设备都叫「本机」。
    await repo.saveDeviceName('');
    expect((await repo.load()).deviceName, SyncSettingsRepository.defaultDeviceNameFor(id));
  });

  test('旧库已有设备 ID 但没有设备名：ensureDeviceId 补默认名', () async {
    await a.into(a.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'sync_device_id', value: '1a2b3c4d-0000-4000-8000-000000000000'),
    );
    final repo = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    expect((await repo.load()).deviceName, '本机');
    await repo.ensureDeviceId();
    expect((await repo.load()).deviceName, '设备-1A2B');
  });

  test('仅进度推送：对端包不含正文/向量，信封 scope=progress', () async {
    await _seed(a, front: 'A 本机问', reps: 2);
    final repo = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    await repo.saveScope(syncScopeProgress);
    await SyncService(
      a,
      settings: repo,
    ).pushNow(passphrase: 'secret123', provider: provider());
    final file = tmp.listSync().whereType<File>().single;
    final text = file.readAsStringSync();
    final env = decodeSyncEnvelope(text);
    expect(env.scope, syncScopeProgress);
    final clear = utf8.decode(
      await openSyncPayload(passphrase: 'secret123', envelope: env),
    );
    expect(clear, isNot(contains('fields_json')));
    expect(clear, isNot(contains('embedding')));
    expect(clear, contains(progressFormat));
  });

  test('仅进度拉取：B 相同卡库同步到复习进度，保留 B 自己的正文和向量', () async {
    await _seed(a, front: 'A 正文', reps: 4);
    await _seed(b, front: 'B 正文', reps: 0);
    final repoA = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    await repoA.saveScope(syncScopeProgress);
    await SyncService(
      a,
      settings: repoA,
    ).pushNow(passphrase: 'secret123', provider: provider());

    final repoB = SyncSettingsRepository(b, secrets: InMemorySyncSecretStore());
    await repoB.saveScope(syncScopeProgress);
    final pull = await SyncService(
      b,
      settings: repoB,
    ).pullNow(passphrase: 'secret123', provider: provider());
    expect(pull.peer.scope, syncScopeProgress);
    expect(pull.report.cardsUpdated, 1);
    expect(pull.report.notesAdded, 0);
    expect(pull.report.cardsAdded, 0);
    final card = await b.select(b.cards).getSingle();
    expect(card.reps, 4);
    expect(card.embedding, isNotNull);
    expect(card.embeddingModelVersion, 'test-model');
    final note = await b.select(b.notes).getSingle();
    expect(note.fieldsJson, contains('B 正文'));
  });

  test('范围不一致：本机完整范围拉取仅进度包被拒绝', () async {
    await _seed(a, front: 'A 正文', reps: 1);
    final repoA = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    await repoA.saveScope(syncScopeProgress);
    await SyncService(
      a,
      settings: repoA,
    ).pushNow(passphrase: 'secret123', provider: provider());
    await _seed(b, front: 'B 正文');
    final repoB = SyncSettingsRepository(b, secrets: InMemorySyncSecretStore());
    await expectLater(
      SyncService(
        b,
        settings: repoB,
      ).pullNow(passphrase: 'secret123', provider: provider()),
      throwsA(isA<FormatException>()),
    );
  });

  test('仅进度推送体积显著小于完整包', () async {
    await _seed(a, front: 'A 正文', reps: 1);
    final fullRepo = SyncSettingsRepository(
      a,
      secrets: InMemorySyncSecretStore(),
    );
    final full = await SyncService(
      a,
      settings: fullRepo,
    ).pushNow(passphrase: 'secret123', provider: provider());
    final progressRepo = SyncSettingsRepository(
      a,
      secrets: InMemorySyncSecretStore(),
    );
    await progressRepo.saveScope(syncScopeProgress);
    final progress = await SyncService(
      a,
      settings: progressRepo,
    ).pushNow(passphrase: 'secret123', provider: provider());
    expect(progress.bytes, lessThan(full.bytes));
  });

  test('GitHub/Gitee 介质在完整范围下被拒绝，切到仅进度才允许', () async {
    await _seed(a, front: 'A 正文', reps: 1);
    final repo = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    await repo.saveMedium('github');
    await expectLater(
      SyncService(a, settings: repo).pushNow(passphrase: 'secret123', provider: provider()),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      SyncService(a, settings: repo).pullNow(passphrase: 'secret123', provider: provider()),
      throwsA(isA<FormatException>()),
    );
    await repo.saveScope(syncScopeProgress);
    final result = await SyncService(a, settings: repo).pushNow(
      passphrase: 'secret123',
      provider: provider(),
    );
    expect(result.bytes, greaterThan(0));
  });
}
