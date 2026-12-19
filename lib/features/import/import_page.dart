import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'models.dart';

class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  ImportPreview? _preview;
  ImportReport? _report;
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    final deck = ref.read(currentDeckProvider);
    if (deck == null) {
      setState(() => _error = '先创建一个科目，导入的卡片会放进当前科目。');
      return;
    }
    setState(() {
      _error = null;
      _report = null;
    });
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return;
    final path = picked.first.path;
    if (path == null) return;
    final fileName = picked.first.name;
    setState(() => _busy = true);
    try {
      final bytes = await File(path).readAsBytes();
      final preview = await ref
          .read(importServiceProvider)
          .parse(fileName: fileName, bytes: bytes, deckId: deck.id);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  Future<void> _commit() async {
    final deck = ref.read(currentDeckProvider);
    final preview = _preview;
    if (deck == null || preview == null) return;
    setState(() => _busy = true);
    try {
      final report = await ref
          .read(importServiceProvider)
          .commit(deckId: deck.id, preview: preview);
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      setState(() {
        _report = report;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: AppStrings.importTitle,
                  subtitle: deck == null ? '未选择科目' : '导入到「${deck.name}」',
                  showBack: true,
                ),
                Expanded(
                  child: ListView(
                    padding: contentPadding(context, bottom: 32),
                    children: [
                      if (_report != null)
                        _ReportCard(report: _report!)
                      else if (_preview != null)
                        _PreviewCard(
                          preview: _preview!,
                          busy: _busy,
                          onConfirm: _commit,
                          onCancel: () => setState(() => _preview = null),
                        )
                      else
                        PaperCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '支持 Anki 导出包（.apkg，兼容 anki2/anki21/anki21b 与新旧库结构）、UTF-8 CSV 与 Markdown/Obsidian 问答（.md/.markdown）。',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.7,
                                  color: t.colors.hint,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '· 映射「两字段正反面卡」与 Anki 填空卡；多字段/含媒体的条目会跳过并逐条报告\n'
                                '· Markdown：每行「问题::答案」，或「Q:/问题：」+「A:/答案：」成块；忽略标题、frontmatter 与 #flashcard 标签\n'
                                '· 不导入媒体文件与复习历史\n'
                                '· 同科目内重复内容会按去重键跳过（填空卡按展开后的答案文本比对）',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.7,
                                  color: t.colors.hint,
                                ),
                              ),
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: _busy ? null : _pick,
                                icon: const Icon(
                                  Icons.file_open_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  _busy
                                      ? AppStrings.importParsing
                                      : AppStrings.importPickFile,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: PaperCard(
                            color: t.colors.danger.withValues(alpha: 0.06),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: t.colors.danger,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: t.colors.danger,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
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

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.preview,
    required this.busy,
    required this.onConfirm,
    required this.onCancel,
  });

  final ImportPreview preview;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preview.fileName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '格式 ${preview.format} · 共解析 ${preview.total} 条',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      value: '${preview.accepted.length}',
                      label: AppStrings.importSuccess,
                      color: t.colors.success,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${preview.skipped.length}',
                      label: AppStrings.importSkipped,
                      color: t.colors.warning,
                    ),
                  ),
                ],
              ),
              if (preview.warnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final warning in preview.warnings)
                  Text(
                    '· $warning',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.6,
                      color: t.colors.hint,
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (preview.skipped.isNotEmpty) ...[
          const SizedBox(height: 16),
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '跳过明细（最多显示 30 条）',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 8),
                for (final skip in preview.skipped.take(30))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '#${skip.index} · ${skip.label}',
                      style: TextStyle(fontSize: 11, color: t.colors.hint),
                    ),
                  ),
                if (preview.skipped.length > 30)
                  Text(
                    '…另有 ${preview.skipped.length - 30} 条',
                    style: TextStyle(fontSize: 11, color: t.colors.hint),
                  ),
              ],
            ),
          ),
        ],
        if (preview.accepted.isNotEmpty) ...[
          const SizedBox(height: 16),
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '预览（前 5 条）',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 8),
                for (final row in preview.accepted.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.front,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.5,
                          ),
                        ),
                        Text(
                          row.back,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: t.colors.text3,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : onCancel,
                child: const Text(AppStrings.cancel),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: busy || preview.accepted.isEmpty ? null : onConfirm,
                child: Text(
                  busy
                      ? '写入中…'
                      : '${AppStrings.importConfirm}（${preview.accepted.length}）',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.report});

  final ImportReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: t.colors.success,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppStrings.importReport,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      value: '${report.inserted}',
                      label: AppStrings.importSuccess,
                      color: t.colors.success,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${report.skipped}',
                      label: AppStrings.importSkipped,
                      color: t.colors.warning,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${report.failed}',
                      label: AppStrings.importFailed,
                      color: t.colors.danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final detail in report.details)
                Text(
                  '· $detail',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.7,
                    color: t.colors.hint,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            await ref.read(decksProvider.notifier).refresh();
            if (!context.mounted) return;
            context.go('/library');
          },
          child: const Text('回到卡库'),
        ),
      ],
    );
  }
}
