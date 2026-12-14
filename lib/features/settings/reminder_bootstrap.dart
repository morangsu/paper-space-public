import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';

/// App 启动时按当前设置重排一次提醒（v3.12）。
///
/// ## 为什么必须有这一层
///
/// 提醒是「排一次、系统每天重复」的。但下列情况会让已排的闹钟失效或过期：
///   · 用户清空了今天所有到期卡（那就**不该**再响）
///   · 用户改了系统时间 / 换了时区
///   · 上一版没排上（当时没卡，后来导入了新卡）
///
/// 所以在主壳挂载时重排一次：每次打开 App 都等于对提醒做一次校准。
/// 放在 AppShell 而不是 main()：这里能拿到 ProviderScope，
/// 也能保证「设置已读完」——main 里读库会和冷启动抢 IO。
class ReminderBootstrap extends ConsumerStatefulWidget {
  const ReminderBootstrap({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ReminderBootstrap> createState() => _ReminderBootstrapState();
}

class _ReminderBootstrapState extends ConsumerState<ReminderBootstrap> {
  @override
  void initState() {
    super.initState();
    // 不 await：提醒排不上不该拖慢首帧，更不该让首屏报错。
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  Future<void> _sync() async {
    try {
      final repo = ref.read(reminderSettingsRepositoryProvider);
      final svc = ref.read(reminderServiceProvider);
      final settings = await repo.load();
      if (!settings.enabled) {
        // 关掉的时候也要 cancel：否则上一轮排的闹钟还会响。
        await svc.cancel();
        return;
      }
      await svc.reschedule(settings);
    } on Object {
      // 提醒是锦上添花，任何失败都不该影响主流程（也不该弹错误）。
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
