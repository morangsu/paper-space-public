import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/onboarding_gate.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

class _Slide {
  const _Slide({
    required this.icon,
    required this.title,
    required this.body,
    this.bullets,
  });

  final IconData icon;
  final String title;
  final String body;
  final List<String>? bullets;
}

const _slides = <_Slide>[
  _Slide(
    icon: Icons.auto_stories_outlined,
    title: '欢迎使用纸间',
    body: '把今天的记忆留到明天。所有数据都在本机，不联网、不上传。',
    bullets: [
      '科目 = 一本册子，复习、统计、参数都按科目生效',
      '支持正反面、填空、选择题三种卡片',
      '可从 Anki（.apkg）或 CSV 导入',
    ],
  ),
  _Slide(
    icon: Icons.insights_outlined,
    title: 'FSRS 负责“什么时候再见到它”',
    body: '每次评分都会更新这张卡的稳定度 S 与难度 D；间隔由 FSRS-6 计算，你的四档评分只表达“这次想起有多费劲”。',
    bullets: ['重来：忘了，重新学', '困难/良好/简单：想起来的难易程度', '答错会降低稳定度，答对会拉长间隔'],
  ),
  _Slide(
    icon: Icons.dashboard_customize_outlined,
    title: '三种卡片',
    body: '一条笔记可以派生多张卡；填空卡每个空一张卡，选择题一张卡。',
    bullets: [
      '正反面：一个问题一个答案',
      '填空：{{c1::答案}}，每个编号一张卡',
      '选择：题干 + 2–6 个选项，选完自动判对错',
    ],
  ),
  _Slide(
    icon: Icons.shield_outlined,
    title: '导入与备份',
    body: '数据只存在本机。建议定期在「设置 → 数据与隐私」导出备份；恢复是合并式，不会清空现有内容。',
  ),
];

/// /onboarding：首启引导（附录 G），?replay=1 表示从设置重看，不写标记。
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key, this.replay = false});

  final bool replay;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _controller = PageController();
  int _index = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    if (widget.replay) {
      if (!mounted) return;
      context.pop();
      return;
    }
    setState(() => _finishing = true);
    await ref
        .read(settingsProvider.notifier)
        .mutate((s) => s.copyWith(onboardingDone: true));
    onboardingRequired = false;
    if (!mounted) return;
    // v2：引导结束后落在总览（默认页）。
    context.go('/overview');
  }

  void _next() {
    if (_index >= _slides.length - 1) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final last = _index >= _slides.length - 1;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _finishing
                        ? null
                        : (widget.replay ? () => context.pop() : _finish),
                    child: Text(widget.replay ? AppStrings.close : '跳过'),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _slides.length,
                    onPageChanged: (index) => setState(() => _index = index),
                    itemBuilder: (context, index) =>
                        _slideView(t, _slides[index]),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _slides.length; i++)
                      Container(
                        width: i == _index ? 22 : 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i == _index
                              ? t.colors.accent
                              : t.colors.borderStrong,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  child: FilledButton(
                    onPressed: _finishing ? null : _next,
                    child: Text(last ? '开始使用' : '下一步'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _slideView(PaperTheme t, _Slide slide) => SingleChildScrollView(
    padding: contentPadding(context, horizontal: 28, top: 8, bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: t.colors.accentSoft,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(slide.icon, size: 30, color: t.colors.accentStrong),
        ),
        const SizedBox(height: 24),
        Text(
          slide.title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          slide.body,
          style: TextStyle(fontSize: 15, height: 1.8, color: t.colors.text2),
        ),
        if (slide.bullets != null) ...[
          const SizedBox(height: 18),
          for (final bullet in slide.bullets!)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: t.colors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      bullet,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.7,
                        color: t.colors.text2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
