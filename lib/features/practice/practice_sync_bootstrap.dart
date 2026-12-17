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
    try {
      final outcome = await runStartupPracticeSync(
        settingsRepo: ref.read(practiceSyncSettingsRepositoryProvider),
        service: ref.read(practiceSyncServiceProvider),
        prepare: () => ref.read(practiceRepositoryProvider).load(),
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
