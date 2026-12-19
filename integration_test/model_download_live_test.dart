import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/tts/sherpa_model_manager.dart';

/// 真机真实网络下载：从官方 GitHub Release 下载 Kokoro v1.1-zh int8，
/// 经大小与 SHA-256 校验、解压安装后检查文件完整性。
/// 运行：`flutter test integration_test/model_download_live_test.dart -d <deviceId>`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('真机：下载 Kokoro 模型并校验安装', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'tts_enabled', value: 'true'),
        );
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'tts_engine', value: 'sherpa'),
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    final manager = SherpaModelManager();
    await manager.deleteModel();

    appRouter.go('/settings/tts');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    final download = find.byKey(const ValueKey('tts-sherpa-download'));
    await tester.scrollUntilVisible(
      download,
      260,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.pumpAndSettle();
    expect(download, findsOneWidget);
    expect(find.textContaining('模型未安装'), findsNWidgets(1));

    // ignore: avoid_print
    print('[LIVE] start official Kokoro model download');
    await tester.tap(download);
    await tester.pump(const Duration(seconds: 1));

    var installed = false;
    var lastDecile = -1;
    final deadline = DateTime.now().add(const Duration(minutes: 12));
    while (DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(seconds: 1));
      installed = find.textContaining('模型已安装：Kokoro').evaluate().isNotEmpty;
      if (installed) break;

      final errorTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? '')
          .where(
            (text) =>
                text.contains('失败') ||
                text.contains('不符') ||
                text.contains('超时'),
          )
          .toList();
      if (errorTexts.isNotEmpty) {
        fail('模型下载失败：${errorTexts.join(' | ')}');
      }

      final progressFinder = find.byType(LinearProgressIndicator);
      if (progressFinder.evaluate().isNotEmpty) {
        final progress = tester
            .widget<LinearProgressIndicator>(progressFinder.first)
            .value;
        if (progress != null) {
          final decile = (progress * 10).floor();
          if (decile > lastDecile) {
            lastDecile = decile;
            // ignore: avoid_print
            print('[LIVE] download progress ${(progress * 100).round()}%');
          }
        }
      }
    }
    expect(installed, isTrue, reason: '12 分钟内未完成模型下载与安装');

    expect(find.text('模型已下载并通过 SHA-256 校验'), findsOneWidget);
    final status = await manager.status();
    expect(status.installed, isTrue);
    var totalBytes = 0;
    await for (final entity in Directory(
      status.directory,
    ).list(recursive: true, followLinks: false)) {
      if (entity is File) totalBytes += await entity.length();
    }
    // ignore: avoid_print
    print('[LIVE] installed model dir bytes=$totalBytes');
    expect(totalBytes, greaterThan(150 * 1024 * 1024));
  }, timeout: const Timeout(Duration(minutes: 15)));
}
