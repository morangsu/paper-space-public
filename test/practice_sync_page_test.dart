import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_sync_page.dart';
import 'package:paper_space/features/practice/practice_sync_secret_store.dart';
import 'package:paper_space/features/practice/practice_sync_settings.dart';

Widget _wrap(
  Widget child,
  PracticeDatabase db,
  PracticeSyncSecretStore secrets,
) => ProviderScope(
  overrides: [
    practiceDatabaseProvider.overrideWithValue(db),
    practiceSyncSecretStoreProvider.overrideWithValue(secrets),
  ],
  child: MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: child,
  ),
);

void main() {
  testWidgets('刷题同步页使用独立配置，保存 GitHub/WebDAV 凭据到独立安全存储', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    final repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    await tester.pumpWidget(_wrap(const PracticeSyncPage(), db, secrets));
    await tester.pumpAndSettle();

    expect(find.text('刷题同步'), findsOneWidget);
    expect(find.textContaining('刷题设备-'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('practice-sync-webdav-url')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('practice-sync-rotate')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-url')),
      'https://dav.example.com/dav/',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-user')),
      'webdav-user',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-password')),
      'webdav-app-pass',
    );
    await tester.tap(find.byKey(const ValueKey('practice-sync-save-config')));
    await tester.pumpAndSettle();
    var saved = await repo.load();
    expect(saved.medium, 'webdav');
    expect(saved.webdavUrl, 'https://dav.example.com/dav/');
    expect(saved.webdavPassword, 'webdav-app-pass');

    await tester.tap(find.widgetWithText(ChoiceChip, 'GitHub'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('practice-sync-github-repo')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-github-repo')),
      'me/practice-sync',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-github-token')),
      'ghp_test_token',
    );
    await tester.tap(find.byKey(const ValueKey('practice-sync-save-config')));
    await tester.pumpAndSettle();
    saved = await repo.load();
    expect(saved.medium, 'github');
    expect(saved.githubRepo, 'me/practice-sync');
    expect(saved.githubToken, 'ghp_test_token');
    // WebDAV 凭据没有被 GitHub 配置覆盖（独立存储）。
    expect(saved.webdavPassword, 'webdav-app-pass');
    expect(await secrets.readHostToken('github'), 'ghp_test_token');
    expect(await secrets.readWebDavPassword(), 'webdav-app-pass');
  });

  testWidgets('同步前校验配置与口令，不触发网络', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    await tester.pumpWidget(_wrap(const PracticeSyncPage(), db, secrets));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-url')),
      'https://dav.example.com/dav/',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-user')),
      'webdav-user',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-password')),
      'webdav-app-pass',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('practice-sync-now')));
    await tester.tap(find.byKey(const ValueKey('practice-sync-now')));
    await tester.pumpAndSettle();
    expect(find.text('刷题同步口令至少 6 位'), findsOneWidget);
    expect(find.text('刷题同步完成'), findsNothing);
  });

  testWidgets('WebDAV 保存时拒绝非本机明文 HTTP 地址', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    final repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    await tester.pumpWidget(_wrap(const PracticeSyncPage(), db, secrets));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-url')),
      'http://dav.example.com/dav/',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-user')),
      'webdav-user',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-password')),
      'webdav-app-pass',
    );
    await tester.tap(find.byKey(const ValueKey('practice-sync-save-config')));
    await tester.pumpAndSettle();
    expect(find.text('WebDAV 需要 HTTPS 地址（明文 HTTP 会暴露账号密码）'), findsWidgets);
    final saved = await repo.load();
    expect(saved.webdavUrl, isEmpty);
  });

  testWidgets('同步策略开关持久化：增量默认开，自动同步存/清口令', (tester) async {
    tester.view.physicalSize = const Size(420, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    final repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    await tester.pumpWidget(_wrap(const PracticeSyncPage(), db, secrets));
    await tester.pumpAndSettle();

    final incremental = find.byKey(const ValueKey('practice-sync-incremental'));
    final progress = find.byKey(const ValueKey('practice-sync-progress'));
    final auto = find.byKey(const ValueKey('practice-sync-auto'));
    expect(incremental, findsOneWidget);
    expect(progress, findsOneWidget);
    expect(auto, findsOneWidget);
    expect(tester.widget<SwitchListTile>(incremental).value, isTrue);
    expect(tester.widget<SwitchListTile>(progress).value, isTrue);
    await tester.tap(incremental);
    await tester.pumpAndSettle();
    expect((await repo.load()).incremental, isFalse);
    await tester.tap(incremental);
    await tester.pumpAndSettle();
    expect((await repo.load()).incremental, isTrue);

    await tester.tap(progress);
    await tester.pumpAndSettle();
    expect((await repo.load()).syncProgress, isFalse);
    expect(tester.widget<SwitchListTile>(progress).value, isFalse);
    await tester.tap(progress);
    await tester.pumpAndSettle();
    expect((await repo.load()).syncProgress, isTrue);
    expect(tester.widget<SwitchListTile>(progress).value, isTrue);

    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-url')),
      'https://dav.example.com/dav/',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-user')),
      'webdav-user',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-webdav-password')),
      'webdav-app-pass',
    );
    await tester.enterText(
      find.byKey(const ValueKey('practice-sync-passphrase')),
      'auto-secret-key',
    );

    await tester.tap(auto);
    await tester.pumpAndSettle();
    var loaded = await repo.load();
    expect(loaded.autoSync, isTrue);
    expect(loaded.hasStoredPassphrase, isTrue);
    expect(await secrets.readPassphrase(), 'auto-secret-key');
    expect(await secrets.readWebDavPassword(), 'webdav-app-pass');
    expect(tester.widget<SwitchListTile>(auto).value, isTrue);

    await tester.tap(auto);
    await tester.pumpAndSettle();
    loaded = await repo.load();
    expect(loaded.autoSync, isFalse);
    expect(loaded.hasStoredPassphrase, isFalse);
    expect(await secrets.readPassphrase(), isNull);
    expect(tester.widget<SwitchListTile>(auto).value, isFalse);
  });

  testWidgets('同步页可生成 128 位随机口令', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    await tester.pumpWidget(_wrap(const PracticeSyncPage(), db, secrets));
    await tester.pumpAndSettle();

    final generate = find.byKey(
      const ValueKey('practice-sync-generate-passphrase'),
    );
    expect(generate, findsOneWidget);
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await tester.pump();

    final field = tester.widget<NativeTextField>(
      find.byKey(const ValueKey('practice-sync-passphrase')),
    );
    expect(field.controller!.text, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(
      find.byKey(const ValueKey('practice-sync-copy-passphrase')),
      findsOneWidget,
    );
  });
}
