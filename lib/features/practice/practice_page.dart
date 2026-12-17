import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'practice_import.dart';
import 'practice_models.dart';
import 'practice_stats.dart';

class PracticePage extends ConsumerStatefulWidget {
  const PracticePage({super.key});

  @override
  ConsumerState<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends ConsumerState<PracticePage> {
  bool _busy = false;

  Future<void> _pickAndImport() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return;
    final file = picked.first;
    final path = file.path;
    if (path == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await File(path).readAsBytes();
      final fallbackTitle = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      final result = parsePracticeBankJson(
        utf8.decode(bytes, allowMalformed: false),
        fallbackTitle: fallbackTitle,
      );
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _ImportPreviewDialog(result: result),
      );
      if (confirmed != true) return;
      final bank = await ref.read(practiceRepositoryProvider).importBank(result);
      if (!mounted) return;
      ref.invalidate(practiceDataProvider);
      _toast('已导入「${bank.title}」：${bank.questions.length} 题');
    } catch (e) {
      if (!mounted) return;
      _toast('导入失败：$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message, {bool error = false}) {
    final t = PaperTheme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? t.colors.danger : null,
      ),
    );
  }

  Future<void> _confirmDelete(PracticeBank bank) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除题库？'),
        content: Text('将删除「${bank.title}」及其作答统计，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(practiceRepositoryProvider).deleteBank(bank.id);
      if (!mounted) return;
      ref.invalidate(practiceDataProvider);
      _toast('已删除题库');
    } catch (e) {
      if (!mounted) return;
      _toast('删除失败：$e', error: true);
    }
  }

  void _showFormatHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('题库 JSON 格式'),
        content: const SingleChildScrollView(
          child: SelectableText(
            '顶层对象：title、source、questions 数组。\n'
            '每道题：id、chapter、type；type 支持 single / multiple / judge / fill / subjective。\n'
            'choice：options 字符串数组，answer 为选项字母（如 A 或 AC）。\n'
            'judge：answer 为 对/错、正确/错误 或 true/false。\n'
            'fill：answer 为可接受答案数组；多空用 answers: [[...],[...]]。\n'
            'subjective：referenceAnswer、可选 scoringPoints、maxScore。\n'
            '可选图片：images 为 data:image/...;base64,... 或纯 base64 字符串。\n'
            '完整格式见仓库 docs/刷题模块-题库格式.md。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final dataAsync = ref.watch(practiceDataProvider);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: '刷题',
                    subtitle: '独立于 FSRS · 临时高强度刷题',
                    showBack: true,
                    actions: [
                      IconButton(
                        tooltip: '题库格式',
                        onPressed: _showFormatHelp,
                        icon: const Icon(Icons.help_outline),
                      ),
                      IconButton(
                        tooltip: '导入题库 JSON',
                        onPressed: _busy ? null : _pickAndImport,
                        icon: const Icon(Icons.file_upload_outlined),
                      ),
                    ],
                  ),
                  Expanded(
                    child: dataAsync.when(
                      loading: () => const Center(
                        child: CircularProgressIndicator(),
                      ),
                      error: (error, stack) => _ErrorBody(
                        message: '$error',
                        onRetry: () => ref.invalidate(practiceDataProvider),
                      ),
                      data: (data) => _buildBody(context, t, data),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, PaperTheme t, PracticeData data) {
    if (data.banks.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('还没有题库', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  '先用 AI 工作台把 PDF/试卷预处理成题库 JSON，再在这里导入。\n'
                  '支持单选、多选、判断、填空、主观题；客观题自动判分，'
                  '主观题由 AI 评分且不计入错题统计。',
                  style: TextStyle(fontSize: 13, height: 1.7, color: t.colors.text2),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _pickAndImport,
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('导入题库 JSON'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        for (final bank in data.banks) ...[
          _BankCard(
            bank: bank,
            data: data,
            onOpen: () => context.push('/practice/bank/${bank.id}'),
            onDelete: () => _confirmDelete(bank),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('读取刷题数据失败', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(message, style: TextStyle(fontSize: 13, color: t.colors.danger)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ],
    );
  }
}

class _BankCard extends StatelessWidget {
  const _BankCard({
    required this.bank,
    required this.data,
    required this.onOpen,
    required this.onDelete,
  });

  final PracticeBank bank;
  final PracticeData data;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final summary = buildOverallSummary(bank, data);
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bank.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    if (bank.source.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        bank.source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: t.colors.hint),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        _Meta('${bank.questions.length} 题'),
                        _Meta('${bank.chapterList.length} 章节'),
                        if (summary.attempts > 0) _Meta('已答 ${summary.attempts} 次'),
                        if (summary.wrongQuestions > 0) _Meta('错题 ${summary.wrongQuestions} 道'),
                        if (summary.subjectiveAttempts > 0)
                          _Meta('主观得分率 ${(summary.subjectiveScoreRate * 100).toStringAsFixed(0)}%'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '删除题库',
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline, color: t.colors.hint),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Text(text, style: TextStyle(fontSize: 12, color: t.colors.text3));
  }
}

class _ImportPreviewDialog extends StatelessWidget {
  const _ImportPreviewDialog({required this.result});
  final PracticeImportResult result;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final typeCounts = <String, int>{};
    for (final q in result.questions) {
      typeCounts[q.typeLabel] = (typeCounts[q.typeLabel] ?? 0) + 1;
    }
    return AlertDialog(
      title: const Text('导入题库'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 420),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(result.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                '${result.questionCount} 题 · ${result.chapterCount} 章节',
                style: TextStyle(fontSize: 13, color: t.colors.text2),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final entry in typeCounts.entries)
                    Text(
                      '${entry.key} ${entry.value}',
                      style: TextStyle(fontSize: 12, color: t.colors.text3),
                    ),
                ],
              ),
              if (result.warnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('提示', style: TextStyle(fontSize: 12, color: t.colors.warning)),
                const SizedBox(height: 4),
                for (final warning in result.warnings.take(12))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '· $warning',
                      style: TextStyle(fontSize: 12, color: t.colors.text2),
                    ),
                  ),
                if (result.warnings.length > 12)
                  Text(
                    '……另有 ${result.warnings.length - 12} 条提示',
                    style: TextStyle(fontSize: 12, color: t.colors.hint),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('确认导入'),
        ),
      ],
    );
  }
}
