import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

/// /overview：v2 新增的启动默认页。
///
/// 阶段 ① 只落地**页面骨架与导航接入**；8 块内容（进度卡、主行动、待办四格、
/// 7 天柱、30 天热力、AI 建议占位、快捷入口）在阶段 ② 里按契约 §3.1 实现。
class OverviewPage extends ConsumerWidget {
  const OverviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: ListView(
              padding: contentPadding(context, top: 12, bottom: 150),
              children: [
                Text(
                  AppStrings.navOverview,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '今天要做什么，一眼看到',
                  style: TextStyle(fontSize: 13, color: t.colors.hint),
                ),
                const SizedBox(height: 20),
                const EmptyState(
                  icon: Icons.dashboard_outlined,
                  title: '总览建设中',
                  hint: '阶段 ② 会在这里放今日进度、待办四格、7 天到期与近 30 天热力。',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
