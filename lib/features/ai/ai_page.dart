import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

/// /ai：v2 新增（替代原导航里的「新建卡片」）。
///
/// 阶段 ① 只落地页面骨架与导航接入；四宫格、最近会话、草稿箱在阶段 ④ 实现。
class AiPage extends ConsumerWidget {
  const AiPage({super.key});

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
                  AppStrings.navAi,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '默认离线；云端 AI 是自选功能',
                  style: TextStyle(fontSize: 13, color: t.colors.hint),
                ),
                const SizedBox(height: 20),
                const EmptyState(
                  icon: Icons.auto_awesome_outlined,
                  title: 'AI 建设中',
                  hint: '阶段 ④ 会在这里放本地/云端状态、四个能力入口与草稿箱。',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
