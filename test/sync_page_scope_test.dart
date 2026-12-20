import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_settings.dart';

/// /sync 页在真实手机视口下的「同步范围」卡片冒烟：
/// 给 settings 播种 onboarding_done，直接落到 /sync，切换「仅复习进度」，
/// 断言无溢出且文案/选中状态正确。
void main() {
  late AppDatabase thisDb;
  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'onboarding_done', value: 'true'),
        );
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '冒烟科目', createdAt: now));
    return db;
  }

  Future<void> boot(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = await seedDb();
    addTearDown(() async => db.close());
    thisDb = db;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          syncSettingsRepositoryProvider.overrideWithValue(
            SyncSettingsRepository(db, secrets: InMemorySyncSecretStore()),
          ),
        ],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  void expectNoOverflow(WidgetTester tester) {
    final error = tester.takeException();
    expect(error, isNull, reason: '页面不应当有溢出：$error');
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 200));
  }

  for (final entry in <String, Size>{
    '360x800': const Size(360, 800),
    '412x915': const Size(412, 915),
  }.entries) {
    testWidgets('[${entry.key}] 同步页显示范围选择且可切换仅进度', (tester) async {
      await boot(tester, entry.value);
      appRouter.go('/sync');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expectNoOverflow(tester);
      expect(find.byKey(const ValueKey('sync-compat-card')), findsOneWidget);
      expect(find.text('版本兼容提醒'), findsOneWidget);
      await scrollTo(tester, find.text('仅复习进度'));
      expect(find.text('同步范围'), findsOneWidget);
      expect(find.text('仅复习进度'), findsOneWidget);
      await tester.tap(find.text('仅复习进度'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expectNoOverflow(tester);
      expect(find.textContaining('只传卡片 FSRS 进度'), findsOneWidget);
      final rows = await thisDb
          .customSelect(
            'SELECT value FROM app_settings WHERE key = ?',
            variables: [Variable.withString('sync_scope')],
          )
          .get();
      expect(rows.single.read<String>('value'), 'progress');
    });

    testWidgets('[${entry.key}] 同步页可切到 GitHub/Gitee 并按条件显示配置表单', (
      tester,
    ) async {
      await boot(tester, entry.value);
      appRouter.go('/sync');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.ensureVisible(find.text('GitHub'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('GitHub'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expectNoOverflow(tester);
      expect(find.text('仓库 owner/repo'), findsOneWidget);
      expect(find.textContaining('GitHub 私有仓库同步'), findsOneWidget);
      await tester.ensureVisible(find.text('Gitee'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Gitee'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expectNoOverflow(tester);
      expect(find.textContaining('Gitee 私有仓库同步'), findsOneWidget);
    });

    testWidgets('[${entry.key}] 同步状态卡可修改设备名，写入后显示新名字', (tester) async {
      await boot(tester, entry.value);
      appRouter.go('/sync');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expectNoOverflow(tester);
      final editButton = find.byTooltip('修改设备名');
      expect(editButton, findsOneWidget);
      await tester.tap(editButton);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '我的测试平板',
      );
      await tester.tap(find.text('确认'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expectNoOverflow(tester);
      expect(find.textContaining('本机：我的测试平板'), findsOneWidget);
      final rows = await thisDb
          .customSelect(
            'SELECT value FROM app_settings WHERE key = ?',
            variables: [Variable.withString('sync_device_name')],
          )
          .get();
      expect(rows.single.read<String>('value'), '我的测试平板');
    });
  }

  testWidgets('同步页可生成 128 位随机口令', (tester) async {
    await boot(tester, const Size(360, 800));
    appRouter.go('/sync');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expectNoOverflow(tester);
    final generate = find.byKey(const ValueKey('sync-generate-passphrase'));
    await scrollTo(tester, generate);
    expect(generate, findsOneWidget);
    await tester.tap(generate);
    await tester.pump();

    final field = tester.widget<NativeTextField>(
      find.byKey(const ValueKey('sync-passphrase')),
    );
    expect(field.controller!.text, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(find.byKey(const ValueKey('sync-copy-passphrase')), findsOneWidget);
  });

  testWidgets('同步页 WebDAV 保存拒绝非本机明文 HTTP', (tester) async {
    await boot(tester, const Size(360, 1200));
    appRouter.go('/sync');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final chip = find.widgetWithText(ChoiceChip, 'WebDAV');
    await scrollTo(tester, chip);
    await tester.tap(chip);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expectNoOverflow(tester);
    await tester.enterText(
      find.byKey(const ValueKey('sync-webdav-url')),
      'http://dav.example.com/dav/',
    );
    await tester.enterText(
      find.byKey(const ValueKey('sync-webdav-user')),
      'webdav-user',
    );
    await tester.enterText(
      find.byKey(const ValueKey('sync-webdav-password')),
      'webdav-app-pass',
    );
    final save = find.text('保存配置');
    await scrollTo(tester, save);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('WebDAV 需要 HTTPS 地址（明文 HTTP 会暴露账号密码）'), findsWidgets);
    final rows = await thisDb
        .customSelect(
          'SELECT value FROM app_settings WHERE key = ?',
          variables: [Variable.withString('sync_webdav_url')],
        )
        .get();
    expect(rows, isEmpty, reason: '明文 HTTP 地址不应写入设置');
  });
}
