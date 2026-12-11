import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'settings_repository.dart';

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final controller = ref.read(settingsProvider.notifier);
    return _SettingsScaffold(
      title: AppStrings.appearance,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('主题', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              RadioGroup<AppThemeMode>(
                groupValue: settings.themeMode,
                onChanged: (value) {
                  if (value == null) return;
                  controller.mutate((s) => s.copyWith(themeMode: value));
                },
                child: Column(
                  children: [
                    for (final mode in AppThemeMode.values)
                      RadioListTile<AppThemeMode>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(switch (mode) {
                          AppThemeMode.system => AppStrings.themeSystem,
                          AppThemeMode.light => AppStrings.themeLight,
                          AppThemeMode.dark => AppStrings.themeDark,
                        }),
                        value: mode,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class A11yPage extends ConsumerWidget {
  const A11yPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final controller = ref.read(settingsProvider.notifier);
    final t = PaperTheme.of(context);
    return _SettingsScaffold(
      title: AppStrings.a11y,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(AppStrings.reducedMotion),
                subtitle: const Text('关闭复习卡切换的过渡动画'),
                value: settings.reducedMotion,
                onChanged: (value) => controller.mutate((s) => s.copyWith(reducedMotion: value)),
              ),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text(AppStrings.fontScale, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                  Text('${(settings.fontScale * 100).round()}%', style: TextStyle(fontSize: 13, color: t.colors.accentStrong, fontWeight: FontWeight.w700)),
                ],
              ),
              Slider(
                value: settings.fontScale,
                min: 0.85,
                max: 1.5,
                divisions: 13,
                onChanged: (value) => controller.mutate((s) => s.copyWith(fontScale: value)),
              ),
              Text(
                'TalkBack 会朗读卡片正反面与四档按钮；触控区不小于 48dp，对比度按 WCAG AA 校验。',
                style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SchedulerPage extends ConsumerWidget {
  const SchedulerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deck = ref.watch(currentDeckProvider);
    final t = PaperTheme.of(context);
    return _SettingsScaffold(
      title: AppStrings.scheduler,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                deck == null ? '先选一个科目' : '这些参数按科目保存（§5.7 typed DeckConfig）',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const SizedBox(height: 12),
              if (deck != null) ...[
                _kv(context, '目标记忆率', '${(deck.config.desiredRetention * 100).round()}%'),
                _kv(context, '学习步骤', '${deck.config.learningStepsMin.join(' / ')} 分钟'),
                _kv(context, '重学步骤', '${deck.config.relearnStepsMin.join(' / ')} 分钟'),
                _kv(context, '每日新卡', '${deck.config.newPerDay}'),
                _kv(context, '每日复习', '${deck.config.reviewPerDay}'),
                _kv(context, '单次会话', '${deck.config.sessionCap} 张'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push('/deck/${deck.id}/settings'),
                  child: const Text('编辑该科目的参数'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _kv(BuildContext context, String label, String value) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(width: 108, child: Text(label, style: TextStyle(fontSize: 12, color: t.colors.hint))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class DataPage extends ConsumerStatefulWidget {
  const DataPage({super.key});

  @override
  ConsumerState<DataPage> createState() => _DataPageState();
}

class _DataPageState extends ConsumerState<DataPage> {
  bool _busy = false;
  String? _lastExport;

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final file = await ref.read(exportServiceProvider).exportJson();
      setState(() {
        _lastExport = file.path;
        _busy = false;
      });
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: '纸间 · 数据导出',
          text: '纸间数据备份（JSON）',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _clearSamples() async {
    final removed = await ref.read(seedServiceProvider).clearSamples();
    await ref.read(decksProvider.notifier).refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已清除 $removed 条示例笔记')));
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return _SettingsScaffold(
      title: AppStrings.data,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('导出', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(
                '把科目、笔记、卡片、复习日志与设置导出为一份 JSON。不包含任何授权状态（V1 无云端授权）。',
                style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.ios_share, size: 18),
                label: Text(_busy ? '导出中…' : AppStrings.exportJson),
              ),
              if (_lastExport != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '已写入：$_lastExport',
                    style: TextStyle(fontSize: 10, color: t.colors.hint),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('恢复', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(
                AppStrings.restorePending,
                style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('示例数据', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(
                '调试构建首次启动会写入两个示例科目；正式包保持空库。',
                style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _clearSamples,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text(AppStrings.clearSample),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return _SettingsScaffold(
      title: AppStrings.about,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: t.colors.accent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.auto_stories, color: t.colors.onAccent, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppStrings.appName, style: Theme.of(context).textTheme.titleLarge),
                      Text(AppStrings.appTagline, style: TextStyle(fontSize: 12, color: t.colors.hint)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _line(context, '版本', '1.0.0 (M1a)'),
              _line(context, '包名', 'io.github.morangsu.paperspace'),
              _line(context, '调度引擎', 'dart-fsrs 2.0.1（FSRS-6，纯 Dart）'),
              _line(context, '数据', '本地 SQLite（Drift），不上传'),
              const SizedBox(height: 12),
              Text(
                '图标素材来自 MIT 许可的 heroicons；界面令牌来自 design/prototypes/v1。',
                style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _line(BuildContext context, String label, String value) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(width: 88, child: Text(label, style: TextStyle(fontSize: 12, color: t.colors.hint))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _SettingsScaffold extends StatelessWidget {
  const _SettingsScaffold({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(title: title, showBack: true),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    children: children,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
