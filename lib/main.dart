import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/db/database.dart';
import 'core/onboarding_gate.dart';
import 'core/providers.dart';
import 'features/error/diagnostics.dart';
import 'features/settings/seed_service.dart';
import 'features/settings/settings_repository.dart';
import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 全局错误钩子：脱敏后记入内存环（不落盘），/error 页可查看。
  // 设计文档 §11 要求日志不得含卡片/笔记正文，钩子只记类型与首行摘要。
  installErrorHandlers();

  final db = AppDatabase(openPaperDatabase('paper_space'));
  final settingsRepo = DriftSettingsRepository(db);
  var settings = await settingsRepo.load();

  // 只在 debug 构建写示例数据；正式包保持空库（Q14 决定）。
  if (kDebugMode && settings.seededVersion < SeedService.currentVersion) {
    final seeded = await SeedService(db)
        .ensureSeeded(seededVersion: settings.seededVersion);
    if (seeded) {
      settings = settings.copyWith(seededVersion: SeedService.currentVersion);
      await settingsRepo.save(settings);
    }
  }

  // 首启引导门：没看过引导就先停在 /onboarding（完成时写标记并跳 /review）。
  onboardingRequired = !settings.onboardingDone;
  // v2 契约 §7.4：启动页可选（默认总览），由路由在首次落地时改写一次。
  bootStartLocation = settings.startLocation;

  runApp(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PaperSpaceApp(),
    ),
  );
}
