import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../error/diagnostics.dart';
import 'practice_startup_sync.dart';

/// 启动后自动执行一次刷题同步。
///
/// 挂在主壳上、首帧之后异步执行；失败只进诊断，不弹窗、不挡首屏。
/// 设置没开自动同步时这一步只读本地配置，不访问网络。
class PracticeSyncBootstrap extends ConsumerStatefulWidget {
  const PracticeSyncBootstrap({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PracticeSyncBootstrap> createState() =>
      _PracticeSyncBootstrapState();
}

class _PracticeSyncBootstrapState extends ConsumerState<PracticeSyncBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (!ref.read(startupPracticeAutoSyncGateProvider.notifier).claim()) return;
    try {
      // 先用一次安全存储探测做闸门：没有存口令（未开启自动同步）时
      // 不打开 practice.sqlite、不构造同步服务，避免给未使用刷题的启动加开销。
      final stored = await ref
          .read(practiceSyncSecretStoreProvider)
          .readPassphrase();
      if (stored == null || stored.trim().length < 6) return;
      final outcome = await runStartupPracticeSync(
        settingsRepo: ref.read(practiceSyncSettingsRepositoryProvider),
        service: ref.read(practiceSyncServiceProvider),
        prepare: () => ref.read(practiceRepositoryProvider).load(),
        storedPassphrase: stored,
      );
      if (outcome.ran) {
        // 同步服务直接从 SQLite 合并；让仓储丢掉旧缓存。
        ref.invalidate(practiceRepositoryProvider);
        ref.invalidate(practiceDataProvider);
      }
    } on Object catch (error) {
      diagnostics.record(error, source: 'practice-sync');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
