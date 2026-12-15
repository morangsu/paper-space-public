import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/app_shell.dart';
import '../../core/app_version.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../ai/ann_index.dart';
import 'backup_bundle.dart';
import 'backup_models.dart';
import 'mix_quota_block.dart';
import 'settings_repository.dart';

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final controller = ref.read(settingsProvider.notifier);
    final t = PaperTheme.of(context);
    return _SettingsScaffold(
      title: AppStrings.appearance,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '主题',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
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
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '启动页',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '打开 App 先落到哪一页（v2 契约 §7.4）。',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: settings.startPage,
                onChanged: (value) {
                  if (value == null) return;
                  controller.mutate((s) => s.copyWith(startPage: value));
                },
                child: Column(
                  children: [
                    for (final option in kStartPageOptions)
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(option.label),
                        subtitle: Text(
                          option.hint,
                          style: TextStyle(fontSize: 11, color: t.colors.hint),
                        ),
                        value: option.id,
                      ),
                  ],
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
              const Text(
                '底部导航顺序',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '只影响手机（<640dp）；侧栏与图标轨顺序固定（v2 契约 §7.3）。',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < settings.navOrder.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    '${i + 1}',
                    style: TextStyle(fontSize: 12, color: t.colors.hint),
                  ),
                  title: Text(
                    kNavDestinations
                        .firstWhere(
                          (d) => d.id == settings.navOrder[i],
                          orElse: () => kNavDestinations.first,
                        )
                        .label,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: '上移',
                        onPressed: i == 0
                            ? null
                            : () => controller.mutate(
                                (s) => s.copyWith(
                                  navOrder: _swappedNavOrder(
                                    s.navOrder,
                                    i,
                                    i - 1,
                                  ),
                                ),
                              ),
                        icon: const Icon(Icons.arrow_upward, size: 18),
                      ),
                      IconButton(
                        tooltip: '下移',
                        onPressed: i == settings.navOrder.length - 1
                            ? null
                            : () => controller.mutate(
                                (s) => s.copyWith(
                                  navOrder: _swappedNavOrder(
                                    s.navOrder,
                                    i,
                                    i + 1,
                                  ),
                                ),
                              ),
                        icon: const Icon(Icons.arrow_downward, size: 18),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => controller.mutate(
                    (s) => s.copyWith(navOrder: kDefaultMobileNavOrder),
                  ),
                  child: const Text('恢复默认'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 启动页选项（v2 契约 §7.4）。
const List<({String id, String label, String hint})> kStartPageOptions = [
  (id: 'overview', label: '总览', hint: '今天要做什么一眼看到'),
  (id: 'review', label: '复习', hint: '打开就直接开始'),
  (id: 'library', label: '卡库', hint: '先看卡片'),
  (id: 'ai', label: 'AI', hint: '先和 AI 对话'),
  (id: 'settings', label: '设置', hint: '先调设置'),
];

List<String> _swappedNavOrder(List<String> order, int a, int b) {
  if (a < 0 || b < 0 || a >= order.length || b >= order.length) return order;
  final next = [...order];
  final tmp = next[a];
  next[a] = next[b];
  next[b] = tmp;
  return next;
}

class A11yPage extends ConsumerWidget {
  const A11yPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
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
                onChanged: (value) =>
                    controller.mutate((s) => s.copyWith(reducedMotion: value)),
              ),
              const Divider(),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      AppStrings.fontScale,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${(settings.fontScale * 100).round()}%',
                    style: TextStyle(
                      fontSize: 13,
                      color: t.colors.accentStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Slider(
                value: settings.fontScale,
                min: 0.85,
                max: 1.5,
                divisions: 13,
                onChanged: (value) =>
                    controller.mutate((s) => s.copyWith(fontScale: value)),
              ),
              Text(
                'TalkBack 会朗读卡片正反面与四档按钮；触控区不小于 48dp，对比度按 WCAG AA 校验。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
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
                _kv(
                  context,
                  '目标记忆率',
                  '${(deck.config.desiredRetention * 100).round()}%',
                ),
                _kv(
                  context,
                  '学习步骤',
                  '${deck.config.learningStepsMin.join(' / ')} 分钟',
                ),
                _kv(
                  context,
                  '重学步骤',
                  '${deck.config.relearnStepsMin.join(' / ')} 分钟',
                ),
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
        const SizedBox(height: 16),
        // v3.2 契约 §2.12：正面音频自动播放，**默认关**。
        const _AudioAutoPlayBlock(),
        const SizedBox(height: 16),
        const MixQuotaSettingsBlock(),
      ],
    );
  }

  Widget _kv(BuildContext context, String label, String value) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// v3.2 契约 §2.12：「正面音频自动播放」开关。
///
/// **默认关** —— 契约原话「复习时突然出声很吓人，需要你自己开」。
class _AudioAutoPlayBlock extends ConsumerWidget {
  const _AudioAutoPlayBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '音频',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('正面音频自动播放', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              '默认关闭。复习时突然出声很吓人，需要你自己开。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
            value: settings.audioAutoPlay,
            onChanged: (value) => ref
                .read(settingsProvider.notifier)
                .mutate((s) => s.copyWith(audioAutoPlay: value)),
          ),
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

  /// v3.5：重建向量索引的进行中状态与上一次结果。
  bool _indexBusy = false;
  String? _indexNote;

  /// v3.5：「重建向量索引」（契约 §2.17 的诊断入口）。
  ///
  /// 平时不用点：卡片增删改后召回会自动重建。它存在的意义是
  /// 「怀疑索引和库不一致」时有个确定性的复位手段。
  Future<void> _rebuildIndex() async {
    final deck = ref.read(currentDeckProvider);
    if (deck == null) return;
    setState(() => _indexBusy = true);
    try {
      final index = await ref.read(vectorRecallProvider).rebuildIndex(deck.id);
      if (!mounted) return;
      setState(() {
        _indexBusy = false;
        _indexNote = index == null
            ? '「${deck.name}」还没有可索引的卡片'
            : '已重建「${deck.name}」：${index.length} 张卡'
                  '${index.skipped > 0 ? '（跳过 ${index.skipped} 张没有可嵌入文本的）' : ''}'
                  ' · ${index.hasIvf ? '${index.clusterCount} 簇' : '暴力扫描'}'
                  ' · ${index.buildMs}ms';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _indexBusy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('重建索引失败：$e')));
    }
  }


  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final file = await ref.read(exportServiceProvider).exportBundleFile();
      setState(() {
        _lastExport = file.path;
        _busy = false;
      });
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/zip')],
          subject: '纸间 · 数据导出',
          text: '纸间数据备份（含图片）',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.pickFiles(type: FileType.any);
      if (picked.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      final path = picked.first.path;
      if (path == null) {
        setState(() => _busy = false);
        return;
      }
      // format 4 是 zip（data.json + media/），format 2/3 是纯 JSON；
      // parseBundleBytes 两种都认，旧包照旧能恢复。
      final bytes = await File(path).readAsBytes();
      final bundle = parseBundleBytes(bytes);
      final decoded = bundle.json;
      final service = ref.read(restoreServiceProvider);
      final preview = await service.preview(decoded);
      if (!mounted) return;
      setState(() => _busy = false);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _RestorePreviewDialog(preview: preview),
      );
      if (confirmed != true) return;

      setState(() => _busy = true);
      ref.read(restoreGateProvider.notifier).set(true);
      late final RestoreReport report;
      try {
        // 图片先落盘（幂等），再写库：库里的引用本来就已经指向这些文件名。
        await service.restoreMedia(bundle.media);
        report = await service.apply(decoded);
      } finally {
        ref.read(restoreGateProvider.notifier).set(false);
      }
      await ref.read(decksProvider.notifier).refresh();
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      setState(() => _busy = false);
      await showDialog<void>(
        context: context,
        builder: (context) => _RestoreReportDialog(report: report),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ref.read(restoreGateProvider.notifier).set(false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('恢复失败：$e')));
    }
  }

  Future<void> _clearSamples() async {
    final removed = await ref.read(seedServiceProvider).clearSamples();
    await ref.read(decksProvider.notifier).refresh();
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已清除 $removed 条示例笔记')));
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
              const Text(
                '导出',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '把科目、笔记、卡片、复习日志、设置与图片导出为一个备份包（.paperbak）。'
                '不含任何授权状态与云端密钥。注意：备份包本身是明文 zip，'
                '请放到可信位置（网盘/他人可见目录请自行加密）。同步传的是同一份数据但不含图片。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.ios_share, size: 18),
                label: Text(_busy ? '导出中…' : AppStrings.exportBackup),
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
              const Text(
                '恢复',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '合并式恢复：同名科目合并、冲突内容按去重键跳过、图片与复习日志随包恢复；'
                '恢复前会先归还本地未完成会话的名额。兼容旧版导出的纯 JSON 文件。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _restore,
                icon: const Icon(Icons.settings_backup_restore, size: 18),
                label: Text(_busy ? '恢复中…' : AppStrings.restoreBackup),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '统计',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '复习量、正确率、连续天数与未来 7 天到期，可按科目或全部科目查看。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push('/stats'),
                icon: const Icon(Icons.bar_chart, size: 18),
                label: const Text('打开统计'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '回收站',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '软删除的科目与卡片会先进入回收站，可恢复或彻底删除（默认保留复习日志）。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push('/trash'),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('打开回收站'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '向量索引',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '本地检索默认逐条比对；卡量超过 ${AnnConfig.cardThreshold} 张、'
                '或一次召回超过 ${AnnConfig.latencyThresholdMs}ms 时自动建倒排索引。'
                '重建不会改变任何卡片内容，只是重算索引。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _indexBusy ? null : _rebuildIndex,
                icon: const Icon(Icons.speed, size: 18),
                label: Text(_indexBusy ? '重建中…' : '重建向量索引'),
              ),
              if (_indexNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _indexNote!,
                    style: TextStyle(fontSize: 10, color: t.colors.hint),
                  ),
                ),
            ],
          ),
        ),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '示例数据',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '调试构建首次启动会写入两个示例科目；正式包保持空库。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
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
                    child: Icon(
                      Icons.auto_stories,
                      color: t.colors.onAccent,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.appName,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        AppStrings.appTagline,
                        style: TextStyle(fontSize: 12, color: t.colors.hint),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // 版本号以前硬编码成 1.0.0，实际早已是 2.0.0，这里改回真的。
              // 现在取构建注入的版本（与 pubspec.yaml 的 version 一致）。
              _line(context, '版本', appVersionString),
              _line(context, '包名', 'io.github.morangsu.paperspace'),
              _line(context, '调度引擎', 'dart-fsrs 2.0.1（FSRS-6，纯 Dart）'),
              _line(context, '数据', '本地 SQLite（Drift），不上传'),
              const SizedBox(height: 12),
              Text(
                '图标素材来自 MIT 许可的 heroicons；界面令牌来自 design/prototypes/v1。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '入门引导',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '重新走一遍首启引导（不会修改数据，也不会重置“已看过”。）',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push('/onboarding?replay=1'),
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('重新查看引导'),
              ),
            ],
          ),
        ),
        if (kDebugMode) ...[
          const SizedBox(height: 16),
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '故障页（调试）',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  '只在 debug 构建出现，用于预览 /error 的版式与诊断信息。',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: t.colors.hint,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    final message = Uri.encodeComponent('磁盘空间不足');
                    final detail = Uri.encodeComponent(
                      '保存失败，草稿已保留。请清理出至少 50 MB 后重试。',
                    );
                    context.push(
                      '/error?message=$message&detail=$detail&retry=/review',
                    );
                  },
                  icon: const Icon(Icons.bug_report_outlined, size: 18),
                  label: const Text('预览故障页'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _line(BuildContext context, String label, String value) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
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
                    padding: contentPadding(context, bottom: 32),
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

class _RestorePreviewDialog extends StatelessWidget {
  const _RestorePreviewDialog({required this.preview});

  final RestorePreview preview;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return AlertDialog(
      title: const Text('确认恢复'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '格式 v${preview.manifest.formatVersion} · schema ${preview.manifest.schemaVersion} · '
                '来自 ${preview.manifest.appVersion}',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
              const SizedBox(height: 12),
              _row('科目', '新建 ${preview.decksNew} · 合并 ${preview.decksMerged}'),
              _row(
                '笔记',
                '写入 ${preview.notesAccepted} · 跳过重复 ${preview.notesSkippedDuplicate}',
              ),
              _row('卡片', '${preview.cardsAccepted}'),
              _row(
                '复习日志',
                '${preview.logsAccepted}（孤儿归档 ${preview.logsOrphaned}）',
              ),
              _row(
                '计数器',
                '合并 ${preview.countersMerged} · 新增 ${preview.countersInserted}',
              ),
              const SizedBox(height: 12),
              for (final warning in preview.warnings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '· $warning',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: t.colors.hint,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                '恢复期间禁止开始复习；同日计数器按 max 合并，预留列归零。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: t.colors.warning,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('开始恢复'),
        ),
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }
}

class _RestoreReportDialog extends StatelessWidget {
  const _RestoreReportDialog({required this.report});

  final RestoreReport report;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return AlertDialog(
      title: const Text('恢复完成'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final line in report.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '· $line',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: t.colors.text2,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                '若恢复了多个同名科目，请到「科目管理」确认当前科目。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: t.colors.hint,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('知道了'),
        ),
      ],
    );
  }
}
