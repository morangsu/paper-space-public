part of 'settings_detail_pages.dart';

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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '开源许可与 LGPL 声明',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '本应用以 MIT 许可发布，包含 flutter_edge_tts 0.0.3（Edge 在线朗读，可选）。'
                '其 Edge v2 认证片段为 LGPL-3.0-or-later，Copyright (C) 2025 rany；'
                '许可证全文、对应源码与重建说明见应用内开源许可页和公开仓库。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const ValueKey('about-licenses-button'),
                onPressed: () {
                  ensureThirdPartyLicensesRegistered();
                  showLicensePage(
                    context: context,
                    applicationName: AppStrings.appName,
                    applicationVersion: appVersionString,
                    applicationLegalese:
                        'MIT License · 含 LGPL-3.0-or-later 组件 flutter_edge_tts',
                  );
                },
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('查看开源许可与对应源码'),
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
