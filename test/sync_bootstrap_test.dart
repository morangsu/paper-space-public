import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';
import 'package:paper_space/features/sync/folder_sync_provider.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/startup_sync.dart';
import 'package:paper_space/features/sync/sync_provider.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_service.dart';
import 'package:paper_space/features/sync/sync_settings.dart';

void main() {
  late Directory tmp;
  late AppDatabase local;
  late AppDatabase remote;
  late InMemorySyncSecretStore secrets;
  late SyncSettingsRepository repo;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('paper_boot_sync_');
    local = AppDatabase.inMemory();
    remote = AppDatabase.inMemory();
    secrets = InMemorySyncSecretStore();
    repo = SyncSettingsRepository(local, secrets: secrets);
    await repo.saveMedium('folder');
    await repo.saveScope('progress');
  });
  tearDown(() async {
    await local.close();
    await remote.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<void> seed(AppDatabase db, {required int reps}) async {
    final deckId = await db.into(db.decks).insert(DecksCompanion.insert(name: '日语', createdAt: 1));
    final noteId = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"问","back":"答"}',
            source: 'seed',
            createdAt: 1000,
            updatedAt: 1000,
            uid: const Value('uid-boot'),
          ),
        );
    await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 2,
            due: 100,
            reps: Value(reps),
            lastReview: Value(reps > 0 ? 100 : null),
          ),
        );
  }

  Future<SyncProvider?> resolve(SyncSettings _) async =>
      FolderSyncProvider(directoryPath: tmp.path);

  test('开启了自动同步：启动后自动合并对端并写出本机包', () async {
    await repo.saveAutoSync(true, passphrase: 'secret123');
    await seed(local, reps: 0);
    await seed(remote, reps: 4);
    final remoteRepo = SyncSettingsRepository(remote, secrets: InMemorySyncSecretStore());
    await remoteRepo.saveScope('progress');
    await SyncService(remote, settings: remoteRepo).pushNow(
      passphrase: 'secret123',
      provider: FolderSyncProvider(directoryPath: tmp.path),
    );

    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: resolve,
    );
    expect(outcome.ran, isTrue);
    expect(outcome.pull, isNotNull);
    expect(outcome.push, isNotNull);
    final card = await local.select(local.cards).getSingle();
    expect(card.reps, 4, reason: '启动后应合并到对端进度');
    final files = tmp.listSync().whereType<File>().toList();
    expect(files.length, 2, reason: '本机也应写出一份自己的包');
  });

  test('未开启自动同步：不碰介质', () async {
    await seed(local, reps: 0);
    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: (_) async => throw StateError('不该被调用'),
    );
    expect(outcome.ran, isFalse);
    expect(outcome.skippedReason, 'auto-sync-off');
    expect(tmp.listSync().whereType<File>().length, 0);
  });

  test('安全存储没口令：不执行同步', () async {
    await repo.saveAutoSync(true, passphrase: 'secret123');
    await repo.clearStoredPassphrase();
    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: (_) async => throw StateError('不该被调用'),
    );
    expect(outcome.ran, isFalse);
    expect(outcome.skippedReason, 'no-stored-passphrase');
  });

  test('SAF 介质不自动同步', () async {
    await repo.saveAutoSync(true, passphrase: 'secret123');
    await repo.saveMedium('saf');
    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: (_) async => throw StateError('不该被调用'),
    );
    expect(outcome.ran, isFalse);
    expect(outcome.skippedReason, 'saf-needs-manual-file');
  });

  test('口令错时自动同步失败但不抛出', () async {
    await repo.saveAutoSync(true, passphrase: 'wrong-pass');
    await seed(local, reps: 0);
    await seed(remote, reps: 4);
    final remoteRepo = SyncSettingsRepository(remote, secrets: InMemorySyncSecretStore());
    await remoteRepo.saveScope('progress');
    await SyncService(remote, settings: remoteRepo).pushNow(
      passphrase: 'secret123',
      provider: FolderSyncProvider(directoryPath: tmp.path),
    );
    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: resolve,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.error, isNotNull);
  });

  test('介质里没有对端包（只有本机或空目录）：不算失败，仍写出本机包', () async {
    await repo.saveAutoSync(true, passphrase: 'secret123');
    await seed(local, reps: 0);
    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: resolve,
    );
    expect(outcome.ran, isTrue);
    expect(outcome.pull, isNull);
    expect(outcome.push, isNotNull);
    expect(tmp.listSync().whereType<File>().length, 1);
  });

  test('有进行中的复习会话时，启动自动同步跳过合并且不关闭会话（仅进度）', () async {
    await repo.saveAutoSync(true, passphrase: 'secret123');
    await seed(local, reps: 0);
    await seed(remote, reps: 4);
    final remoteRepo = SyncSettingsRepository(
      remote,
      secrets: InMemorySyncSecretStore(),
    );
    await remoteRepo.saveScope('progress');
    await SyncService(remote, settings: remoteRepo).pushNow(
      passphrase: 'secret123',
      provider: FolderSyncProvider(directoryPath: tmp.path),
    );
    final deck = await local.select(local.decks).getSingle();
    final started = await DriftReviewRepository(local).startSession(
      deckId: deck.id,
      now: DateTime.now().toUtc(),
    );
    expect(started, isNotNull);

    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: resolve,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.error, isA<SyncActiveSessionException>());
    final session = await (local.select(local.reviewSessions)
          ..where((t) => t.id.equals(started!.sessionId)))
        .getSingle();
    expect(session.status, 0, reason: '进行中的会话不能被自动同步关闭');
    final card = await local.select(local.cards).getSingle();
    expect(card.reps, 0, reason: '对端进度不能合并进正在复习的库');
  });

  test('有进行中的复习会话时，完整同步同样跳过合并且不关闭会话', () async {
    await repo.saveScope('full');
    await repo.saveAutoSync(true, passphrase: 'secret123');
    await seed(local, reps: 0);
    await seed(remote, reps: 4);
    final remoteRepo = SyncSettingsRepository(
      remote,
      secrets: InMemorySyncSecretStore(),
    );
    await remoteRepo.saveScope('full');
    await SyncService(remote, settings: remoteRepo).pushNow(
      passphrase: 'secret123',
      provider: FolderSyncProvider(directoryPath: tmp.path),
    );
    final deck = await local.select(local.decks).getSingle();
    final started = await DriftReviewRepository(local).startSession(
      deckId: deck.id,
      now: DateTime.now().toUtc(),
    );
    expect(started, isNotNull);

    final outcome = await runStartupSync(
      settingsRepo: repo,
      service: SyncService(local, settings: repo),
      resolveProvider: resolve,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.error, isA<SyncActiveSessionException>());
    final session = await (local.select(local.reviewSessions)
          ..where((t) => t.id.equals(started!.sessionId)))
        .getSingle();
    expect(session.status, 0, reason: '进行中的会话不能被自动同步关闭');
    final card = await local.select(local.cards).getSingle();
    expect(card.reps, 0, reason: '对端进度不能合并进正在复习的库');
  });
}
