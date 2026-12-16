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

Future<void> _seed(AppDatabase db, {required String uid, required int reps}) async {
  final deckId = await db.into(db.decks).insert(DecksCompanion.insert(name: '日语', createdAt: 1));
  final noteId = await db.into(db.notes).insert(
        NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{"front":"问","back":"答"}',
          source: 'seed',
          createdAt: 1000,
          updatedAt: 1000,
          uid: Value(uid),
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

void main() {
  late Directory tmp;
  late AppDatabase a;
  late AppDatabase b;
  late AppDatabase c;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('paper_sync_multi_');
    a = AppDatabase.inMemory();
    b = AppDatabase.inMemory();
    c = AppDatabase.inMemory();
  });
  tearDown(() async {
    await a.close();
    await b.close();
    await c.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  FolderSyncProvider provider() => FolderSyncProvider(directoryPath: tmp.path);

  SyncSettingsRepository repo(AppDatabase db) =>
      SyncSettingsRepository(db, secrets: InMemorySyncSecretStore());

  test('多对端：A 一次合并 B、C 两份包', () async {
    await repo(a).saveScope(syncScopeProgress);
    await repo(b).saveScope(syncScopeProgress);
    await repo(c).saveScope(syncScopeProgress);
    await _seed(a, uid: 'uid-a', reps: 0);
    await _seed(b, uid: 'uid-a', reps: 1);
    await _seed(c, uid: 'uid-a', reps: 2);
    await SyncService(b, settings: repo(b)).pushNow(passphrase: 'secret123', provider: provider());
    await SyncService(c, settings: repo(c)).pushNow(passphrase: 'secret123', provider: provider());

    final result = await SyncService(a, settings: repo(a)).pullNow(
      passphrase: 'secret123',
      provider: provider(),
    );
    expect(result.mergedPeers.length, 2);
    expect(result.otherPeers, 1);
    expect(result.skippedPeers, 0);
    expect(result.report.cardsUpdated, greaterThanOrEqualTo(1));
    expect(result.warnings, isEmpty, reason: '两份都合并了，不应再有「只合并一份」警告');
    final card = await a.select(a.cards).getSingle();
    expect(card.reps, 2, reason: '两份包逐份合并后应取到进度更新的那一侧');
  });

  test('多对端：范围/口令不一致的对端跳过，其余照常合并', () async {
    await repo(a).saveScope(syncScopeProgress);
    await repo(b).saveScope(syncScopeProgress);
    await repo(c).saveScope(syncScopeProgress);
    await _seed(a, uid: 'uid-a', reps: 0);
    await _seed(b, uid: 'uid-a', reps: 1);
    await _seed(c, uid: 'uid-a', reps: 2);
    await SyncService(b, settings: repo(b)).pushNow(passphrase: 'secret123', provider: provider());
    await SyncService(c, settings: repo(c)).pushNow(passphrase: 'other-pass', provider: provider());
    final result = await SyncService(a, settings: repo(a)).pullNow(
      passphrase: 'secret123',
      provider: provider(),
    );
    expect(result.mergedPeers.length, 1);
    expect(result.skippedPeers, 1);
    expect(result.warnings.any((w) => w.contains('解不开')), isTrue);
  });

  test('口令全部解不开时仍抛 SyncPassphraseException', () async {
    await _seed(a, uid: 'uid-a', reps: 0);
    await SyncService(a, settings: repo(a)).pushNow(passphrase: 'secret123', provider: provider());
    await expectLater(
      SyncService(b, settings: repo(b)).pullNow(passphrase: 'wrong-pass', provider: provider()),
      throwsA(isA<SyncPassphraseException>()),
    );
  });

  test('增量：基线经对端确认后才前移，增量包只含变化行', () async {
    final repoA = repo(a);
    final repoB = repo(b);
    await repoA.saveScope(syncScopeProgress);
    await repoB.saveScope(syncScopeProgress);
    await repoA.saveIncremental(true);
    await _seed(a, uid: 'uid-a', reps: 0);
    await _seed(b, uid: 'uid-a', reps: 0);

    // 第一轮：A 全量 → B 合并 → B 回推确认
    final first = await SyncService(a, settings: repoA).pushNow(passphrase: 'secret123', provider: provider());
    expect(first.incremental, isFalse, reason: '没有基线时必须全量');
    await SyncService(b, settings: repoB).pullNow(passphrase: 'secret123', provider: provider());
    await SyncService(b, settings: repoB).pushNow(passphrase: 'secret123', provider: provider());
    await SyncService(a, settings: repoA).pullNow(passphrase: 'secret123', provider: provider());
    final promoted = await repoA.readPushState();
    expect(promoted.baseline, isNotNull, reason: '对端确认后基线应晋升');

    // 第二轮：A 只改一张卡，应发增量
    await a.update(a.cards).write(CardsCompanion(reps: const Value(3), lastReview: const Value(500)));
    final second = await SyncService(a, settings: repoA).pushNow(passphrase: 'secret123', provider: provider());
    expect(second.incremental, isTrue, reason: '有已确认基线时应发增量');
    expect(second.rows['cards'], 1);

    // B 用增量包合并，进度同步到
    final pullB = await SyncService(b, settings: repoB).pullNow(passphrase: 'secret123', provider: provider());
    expect(pullB.report.cardsUpdated, 1);
    expect((await b.select(b.cards).getSingle()).reps, 3);
  });

  test('增量：出现新对端时回退全量（不会漏数据）', () async {
    final repoA = repo(a);
    final repoB = repo(b);
    await repoA.saveScope(syncScopeProgress);
    await repoB.saveScope(syncScopeProgress);
    await repoA.saveIncremental(true);
    await _seed(a, uid: 'uid-a', reps: 0);
    await _seed(b, uid: 'uid-a', reps: 0);
    await _seed(c, uid: 'uid-a', reps: 0);
    await SyncService(a, settings: repoA).pushNow(passphrase: 'secret123', provider: provider());
    await SyncService(b, settings: repoB).pullNow(passphrase: 'secret123', provider: provider());
    await SyncService(b, settings: repoB).pushNow(passphrase: 'secret123', provider: provider());
    await SyncService(a, settings: repoA).pullNow(passphrase: 'secret123', provider: provider());

    // C 出现：它没确认过 A 的基线，A 必须回退全量
    final repoC = repo(c);
    await repoC.saveScope(syncScopeProgress);
    await SyncService(c, settings: repoC).pushNow(passphrase: 'secret123', provider: provider());
    await SyncService(a, settings: repoA).pullNow(passphrase: 'secret123', provider: provider());
    await a.update(a.cards).write(CardsCompanion(reps: const Value(5), lastReview: const Value(900)));
    final result = await SyncService(a, settings: repoA).pushNow(passphrase: 'secret123', provider: provider());
    expect(result.incremental, isFalse, reason: '新对端还没 ack，必须发全量');
  });

  test('口令轮换：旧口令验证后重写本机包，旧口令解不开新包', () async {
    final repoA = repo(a);
    await repoA.saveScope(syncScopeProgress);
    await _seed(a, uid: 'uid-a', reps: 1);
    await SyncService(a, settings: repoA).pushNow(passphrase: 'old-pass', provider: provider());
    final rotated = await SyncService(a, settings: repoA).rotatePassphrase(
      oldPassphrase: 'old-pass',
      newPassphrase: 'new-pass',
      provider: provider(),
    );
    expect(rotated.bytes, greaterThan(0));
    final env = decodeSyncEnvelope(
      provider().fileFor((await repoA.load()).deviceId).readAsStringSync(),
    );
    await expectLater(
      openSyncPayload(passphrase: 'old-pass', envelope: env),
      throwsA(isA<SyncPassphraseException>()),
    );
    final clear = await openSyncPayload(passphrase: 'new-pass', envelope: env);
    expect(utf8.decode(clear), contains(progressFormat));
  });

  test('口令轮换：旧口令错则拒绝，不改写本机包', () async {
    final repoA = repo(a);
    await repoA.saveScope(syncScopeProgress);
    await _seed(a, uid: 'uid-a', reps: 1);
    await SyncService(a, settings: repoA).pushNow(passphrase: 'old-pass', provider: provider());
    final before = provider().fileFor((await repoA.load()).deviceId).readAsStringSync();
    await expectLater(
      SyncService(a, settings: repoA).rotatePassphrase(
        oldPassphrase: 'wrong-pass',
        newPassphrase: 'new-pass',
        provider: provider(),
      ),
      throwsA(isA<SyncPassphraseException>()),
    );
    final after = provider().fileFor((await repoA.load()).deviceId).readAsStringSync();
    expect(after, before);
  });

  test('增量开关与自动同步口令存安全存储，关闭后仍可清除', () async {
    final secrets = InMemorySyncSecretStore();
    final r = SyncSettingsRepository(a, secrets: secrets);
    expect((await r.load()).incremental, isFalse);
    await r.saveIncremental(true);
    expect((await r.load()).incremental, isTrue);
    await expectLater(r.saveAutoSync(true, passphrase: '123'), throwsA(isA<ArgumentError>()));
    await r.saveAutoSync(true, passphrase: 'secret123');
    final s = await r.load();
    expect(s.autoSync, isTrue);
    expect(s.hasStoredPassphrase, isTrue);
    expect(await secrets.readPassphrase(), 'secret123');
    await r.clearStoredPassphrase();
    expect(await secrets.readPassphrase(), isNull);
    expect((await r.load()).hasStoredPassphrase, isFalse);
  });
}
