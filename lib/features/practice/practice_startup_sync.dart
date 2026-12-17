import 'package:flutter/foundation.dart';

import '../error/diagnostics.dart';
import 'practice_sync_medium.dart';
import 'practice_sync_service.dart';
import 'practice_sync_settings.dart';

/// 启动后自动刷题同步的一次执行结果（供测试与诊断用）。
class PracticeStartupSyncOutcome {
  const PracticeStartupSyncOutcome({
    required this.ran,
    this.skippedReason,
    this.report,
    this.error,
  });

  final bool ran;
  final String? skippedReason;
  final PracticeSyncReport? report;
  final Object? error;
}

/// 启动后自动刷题同步的纯逻辑入口。
///
/// 只有同时满足：开了自动同步、介质配置完整、安全存储里有口令，才先确保
/// 旧 JSON 已迁移到 SQLite，再执行一次「先合并、后写包」的同步。
/// 任何失败只记诊断，不抛出、不挡首屏。
Future<PracticeStartupSyncOutcome> runStartupPracticeSync({
  required PracticeSyncSettingsRepository settingsRepo,
  required PracticeSyncService service,
  required Future<void> Function() prepare,
  String? storedPassphrase,
}) async {
  try {
    final settings = await settingsRepo.loadForSync();
    if (!settings.autoSync) {
      return const PracticeStartupSyncOutcome(
        ran: false,
        skippedReason: 'auto-sync-off',
      );
    }
    if (!_configured(settings)) {
      return const PracticeStartupSyncOutcome(
        ran: false,
        skippedReason: 'medium-not-configured',
      );
    }
    final passphrase =
        storedPassphrase ?? await settingsRepo.readStoredPassphrase();
    if (passphrase == null || passphrase.trim().length < 6) {
      return const PracticeStartupSyncOutcome(
        ran: false,
        skippedReason: 'no-stored-passphrase',
      );
    }
    await prepare();
    final report = await service.syncNow(passphrase: passphrase);
    return PracticeStartupSyncOutcome(ran: true, report: report);
  } on Object catch (error) {
    diagnostics.record(error, source: 'practice-sync');
    debugPrint('[boot] practice startup sync failed: ${error.runtimeType}');
    return PracticeStartupSyncOutcome(ran: false, error: error);
  }
}

bool _configured(PracticeSyncSettings settings) {
  switch (settings.medium) {
    case practiceMediumWebDav:
      return settings.hasWebDav;
    case practiceMediumGithub:
      return settings.hasGithub;
    case practiceMediumGitee:
      return settings.hasGitee;
    case practiceMediumFolder:
      return true;
    default:
      return false;
  }
}
