import 'package:flutter/foundation.dart';

import '../error/diagnostics.dart';
import 'sync_medium.dart';
import 'sync_provider.dart';
import 'sync_service.dart';
import 'sync_settings.dart';

/// 启动自动同步的一次执行结果（供测试与诊断用）。
class StartupSyncOutcome {
  const StartupSyncOutcome({
    required this.ran,
    this.skippedReason,
    this.pull,
    this.push,
    this.error,
    this.warnings = const [],
  });

  final bool ran;
  final String? skippedReason;
  final SyncPullResult? pull;
  final SyncPushResult? push;
  final Object? error;
  final List<String> warnings;
}

/// 启动后自动同步的纯逻辑入口：与 Widget 解耦，方便单测。
///
/// 只有同时满足：开了自动同步、介质不是 SAF、介质配置完整、安全存储里有口令，
/// 才按「先合并所有对端，再保存本机」执行一次。任何失败只记诊断，不抛出。
Future<StartupSyncOutcome> runStartupSync({
  required SyncSettingsRepository settingsRepo,
  required SyncService service,
  required Future<SyncProvider?> Function(SyncSettings settings) resolveProvider,
}) async {
  try {
    final settings = await settingsRepo.load();
    if (!settings.autoSync) {
      return const StartupSyncOutcome(ran: false, skippedReason: 'auto-sync-off');
    }
    if (settings.medium == mediumSaf) {
      return const StartupSyncOutcome(ran: false, skippedReason: 'saf-needs-manual-file');
    }
    final configured = switch (settings.medium) {
      mediumWebDav => settings.hasWebDav,
      mediumGithub => settings.hasGithub,
      mediumGitee => settings.hasGitee,
      _ => true,
    };
    if (!configured) {
      return const StartupSyncOutcome(ran: false, skippedReason: 'medium-not-configured');
    }
    final passphrase = await settingsRepo.readStoredPassphrase();
    if (passphrase == null || passphrase.trim().length < 6) {
      return const StartupSyncOutcome(ran: false, skippedReason: 'no-stored-passphrase');
    }
    final provider = await resolveProvider(settings);
    if (provider == null) {
      return const StartupSyncOutcome(ran: false, skippedReason: 'no-provider');
    }
    // 先合并所有对端。介质里还没有对端可合并（首次使用、空目录、只有本机自己的包）
    // 不算失败，继续保存本机包；口令错/格式错则抛出并中止，避免用错口令覆盖本机包。
    SyncPullResult? pull;
    var pullWarnings = const <String>[];
    try {
      final result = await service.pullNow(
        passphrase: passphrase,
        provider: provider,
        preserveActiveSessions: true,
      );
      pull = result;
      pullWarnings = result.warnings;
    } on SyncIoException {
      pull = null;
    }
    final push = await service.pushNow(passphrase: passphrase, provider: provider);
    return StartupSyncOutcome(
      ran: true,
      pull: pull,
      push: push,
      warnings: pullWarnings,
    );
  } on Object catch (error) {
    diagnostics.record(error, source: 'sync');
    debugPrint('[boot] startup sync failed: ${error.runtimeType}');
    return StartupSyncOutcome(ran: false, error: error);
  }
}
