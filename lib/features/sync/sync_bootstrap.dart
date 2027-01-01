import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../error/diagnostics.dart';
import 'sync_provider.dart';
import 'startup_sync.dart';
import 'sync_settings.dart';

/// 启动后自动同步一次。
///
/// 复用 [ReminderBootstrap] 的挂载方式：挂在主壳上、首帧之后异步执行，
/// 失败只记诊断（不弹窗、不挡首屏）。只在同时满足以下条件时执行：
/// - 用户开了「启动后自动同步一次」；
/// - 介质不是 SAF（SAF 每次都要手选文件，无法自动）；
/// - 系统安全存储里有口令；
/// - 介质配置完整（WebDAV/GitHub/Gitee）。
///
/// 顺序固定为「先合并所有对端，再保存本机」；这样推出去的包已经包含刚合并的内容。
class SyncBootstrap extends ConsumerStatefulWidget {
  const SyncBootstrap({super.key, required this.child, this.resolveProvider});

  final Widget child;
  /// 测试用：覆盖「按设置挑介质」这一步，避免碰平台通道。
  final Future<SyncProvider?> Function(SyncSettings settings)? resolveProvider;

  @override
  ConsumerState<SyncBootstrap> createState() => _SyncBootstrapState();
}

class _SyncBootstrapState extends ConsumerState<SyncBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (!ref.read(startupMainAutoSyncGateProvider.notifier).claim()) return;
    try {
      final outcome = await runStartupSync(
        settingsRepo: ref.read(syncSettingsRepositoryProvider),
        service: ref.read(syncServiceProvider),
        resolveProvider:
            widget.resolveProvider ?? ref.read(syncProviderResolverProvider),
      );
      if (outcome.ran) {
        ref.read(dataRevisionProvider.notifier).bump();
      }
    } on Object catch (error) {
      diagnostics.record(error, source: 'sync');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
