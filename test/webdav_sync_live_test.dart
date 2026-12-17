import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_service.dart';
import 'package:paper_space/features/sync/sync_settings.dart';
import 'package:paper_space/features/sync/webdav_sync_provider.dart';

/// 真实 WebDAV 上的三端同步（A/B/C 三个库）：凭据只从环境变量读，
///   SYNC_DAV_URL / SYNC_DAV_USER / SYNC_DAV_PASS
/// 用独立子目录，跑完清理自己写出的包。
void main() {
  final url = Platform.environment['SYNC_DAV_URL'] ?? '';
  final user = Platform.environment['SYNC_DAV_USER'] ?? '';
  final pass = Platform.environment['SYNC_DAV_PASS'] ?? '';
  final configured = url.isNotEmpty && user.isNotEmpty && pass.isNotEmpty;
  final directory = Platform.environment['SYNC_DAV_DIR'] ?? 'paper_space_dsh_multi';
  const syncPass = 'live-pass-123';

  WebDavSyncProvider provider() => WebDavSyncProvider(
        config: WebDavConfig(
          baseUrl: url,
          username: user,
          password: pass,
          directory: directory,
        ),
      );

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
            uid: const Value('uid-live-multi'),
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

  test('真实 WebDAV：A/B/C 三端合并与增量', () async {
    final a = AppDatabase.inMemory();
    final b = AppDatabase.inMemory();
    final c = AppDatabase.inMemory();
    addTearDown(() async {
      await a.close();
      await b.close();
      await c.close();
    });
    final ra = SyncSettingsRepository(a, secrets: InMemorySyncSecretStore());
    final rb = SyncSettingsRepository(b, secrets: InMemorySyncSecretStore());
    final rc = SyncSettingsRepository(c, secrets: InMemorySyncSecretStore());
    for (final r in [ra, rb, rc]) {
      await r.saveScope('progress');
    }
    await ra.saveIncremental(true);
    await seed(a, reps: 0);
    await seed(b, reps: 0);
    await seed(c, reps: 0);

    final pa = provider();
    final pb = provider();
    final pc = provider();
    final deviceA = await ra.ensureDeviceId();
    final deviceB = await rb.ensureDeviceId();
    final deviceC = await rc.ensureDeviceId();
    addTearDown(() async {
      final token = base64Encode(utf8.encode('$user:$pass'));
      for (final id in [deviceA, deviceB, deviceC]) {
        try {
          await http.delete(pa.fileUri(id), headers: {'authorization': 'Basic $token'});
        } on Object {
          // 清理失败不影响测试结论；包是加密的，且目录独立。
        }
      }
    });

    // 首轮：A 全量 → B/C 各自合并 → B/C 回推确认
    final firstA = await SyncService(a, settings: ra).pushNow(passphrase: syncPass, provider: pa);
    expect(firstA.incremental, isFalse);
    await SyncService(b, settings: rb).pullNow(passphrase: syncPass, provider: pb);
    await SyncService(c, settings: rc).pullNow(passphrase: syncPass, provider: pc);
    await b.update(b.cards).write(CardsCompanion(reps: const Value(2), lastReview: const Value(300)));
    await c.update(c.cards).write(CardsCompanion(reps: const Value(4), lastReview: const Value(400)));
    await SyncService(b, settings: rb).pushNow(passphrase: syncPass, provider: pb);
    await SyncService(c, settings: rc).pushNow(passphrase: syncPass, provider: pc);

    // A 一次合并 B、C 两份对端包，并确认收到
    final pullA = await SyncService(a, settings: ra).pullNow(passphrase: syncPass, provider: pa);
    expect(pullA.mergedPeers.length, 2, reason: 'WebDAV 目录里应同时有 B、C 两份对端包');
    expect(pullA.skippedPeers, 0);
    expect((await a.select(a.cards).getSingle()).reps, 4);

    // A 再推：B/C 都已合并过 A 的包并回推确认，A 应有可用基线，只发增量
    final secondA = await SyncService(a, settings: ra).pushNow(passphrase: syncPass, provider: pa);
    expect(secondA.incremental, isTrue, reason: 'B/C 都确认后应走增量');
    expect(secondA.rows['cards'], lessThanOrEqualTo(1));

    // B 用增量包拿到 C 的进度
    await SyncService(b, settings: rb).pullNow(passphrase: syncPass, provider: pb);
    expect((await b.select(b.cards).getSingle()).reps, 4);
  }, skip: configured ? false : '未设置 SYNC_DAV_URL/USER/PASS，跳过真实 WebDAV 三端测试');
}
