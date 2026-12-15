import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_settings.dart';

/// P1-4：WebDAV 密码不再写 SQLite 的 app_settings，改存 secure storage；
/// 旧版本遗留的明文密码首次读取时迁移并清空。
void main() {
  late AppDatabase db;
  late InMemorySyncSecretStore secrets;
  late SyncSettingsRepository repo;

  setUp(() {
    db = AppDatabase.inMemory();
    secrets = InMemorySyncSecretStore();
    repo = SyncSettingsRepository(db, secrets: secrets);
  });
  tearDown(() async => db.close());

  Future<String?> rawSetting(String key) async {
    final rows = await db.customSelect(
      'SELECT value FROM app_settings WHERE key = ?',
      variables: [Variable(key)],
    ).get();
    return rows.isEmpty ? null : rows.single.read<String>('value');
  }

  test('保存 WebDAV：密码进安全存储，DB 里不落明文', () async {
    await repo.saveWebDav(url: 'https://example.com/dav/', user: 'me', password: 'app-pass-123');

    expect(await secrets.readWebDavPassword(), 'app-pass-123');
    final saved = await repo.load();
    expect(saved.webdavPassword, 'app-pass-123');
    expect(saved.hasWebDav, isTrue);
    // 关键：SQLite app_settings 里没有密码（空串或不存在）。
    final raw = await rawSetting('sync_webdav_password');
    expect(raw == null || raw.isEmpty, isTrue, reason: 'DB 里不应残留密码：$raw');
  });

  test('清除 WebDAV：安全存储也被清空', () async {
    await repo.saveWebDav(url: 'https://example.com/dav/', user: 'me', password: 'app-pass-123');
    await repo.clearWebDav();
    expect(await secrets.readWebDavPassword(), isNull);
    final s = await repo.load();
    expect(s.hasWebDav, isFalse);
    expect(s.webdavPassword, isEmpty);
  });

  test('旧版明文密码首次读取时迁移到安全存储并从 DB 清掉', () async {
    // 模拟旧版本：明文密码已在 app_settings。
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'sync_webdav_password', value: 'legacy-password'),
    );
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'sync_webdav_url', value: 'https://dav.example.com/'),
    );
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'sync_webdav_user', value: 'me'),
    );

    final s = await repo.load();
    expect(s.webdavPassword, 'legacy-password', reason: '迁移当次仍读得到旧密码');
    expect(await secrets.readWebDavPassword(), 'legacy-password');
    final raw = await rawSetting('sync_webdav_password');
    expect(raw == null || raw.isEmpty, isTrue, reason: '迁移后 DB 不应再有明文');
  });

  test('无密码时 load 不炸，hasWebDav 为 false', () async {
    final s = await repo.load();
    expect(s.webdavPassword, isEmpty);
    expect(s.hasWebDav, isFalse);
  });
}
