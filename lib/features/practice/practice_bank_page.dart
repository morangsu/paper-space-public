import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'practice_models.dart';
import 'practice_stats.dart';

const _allChapters = '__all__';

class PracticeBankPage extends ConsumerStatefulWidget {
  const PracticeBankPage({super.key, required this.bankId});
  final String bankId;

  @override
  ConsumerState<PracticeBankPage> createState() => _PracticeBankPageState();
}

class _PracticeBankPageState extends ConsumerState<PracticeBankPage> {
  String? _chapter;
  bool _exporting = false;

  Future<void> _startSession(
    PracticeBank bank, {
    String? chapter,
    bool wrongOnly = false,
  }) async {
    final params = <String, String>{};
    if (chapter != null) params['chapter'] = chapter;
    if (wrongOnly) params['wrong'] = '1';
    final query = params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
    await context.push('/practice/session/${bank.id}$query');
    if (!mounted) return;
    ref.invalidate(practiceDataProvider);
  }

  Future<void> _exportCsv({
    required String fileName,
    required String csv,
    required String subject,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final dir = await getApplicationSupportDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File(p.join(dir.path, '${fileName}_$stamp.csv'));
      await file.writeAsString('\uFEFF$csv', encoding: utf8);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: subject,
          text: subject,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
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
            child: dataAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => _BankError(
                message: '$error',
                onRetry: () => ref.invalidate(practiceDataProvider),
              ),
              data: (data) {
                final bank = data.bankById(widget.bankId);
                if (bank == null) {
                  return _BankError(
                    message: '题库不存在，可能已被删除。',
                    onRetry: () => ref.invalidate(practiceDataProvider),
                  );
                }
                return _buildBank(context, t, data, bank);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBank(
    BuildContext context,
    PaperTheme t,
    PracticeData data,
    PracticeBank bank,
  ) {
    final overall = buildOverallSummary(bank, data);
    final chapters = bank.chapterList;
    final effectiveChapter =
        _chapter != null && chapters.contains(_chapter) ? _chapter : null;
    return ContentWidth(
      child: DefaultTabController(
        length: 3,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: bank.title,
              subtitle:
                  '${bank.questions.length} 题 · ${chapters.length} 章节 · '
                  '错题 ${overall.wrongQuestions} 道',
              showBack: true,
            ),
            const TabBar(
              tabs: [Tab(text: '练习'), Tab(text: '错题'), Tab(text: '统计')],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildPracticeTab(context, t, bank, data, effectiveChapter),
                  _buildWrongTab(context, t, bank, data, effectiveChapter),
                  _buildStatsTab(context, t, bank, data, overall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chapterFilter(PaperTheme t, PracticeBank bank, String? effective) {
    return PaperCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Row(
        children: [
          Icon(Icons.filter_list, size: 18, color: t.colors.text3),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: effective ?? _allChapters,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: _allChapters,
                    child: Text('全部章节'),
                  ),
                  for (final chapter in bank.chapterList)
                    DropdownMenuItem(value: chapter, child: Text(chapter)),
                ],
                onChanged: (value) {
                  setState(() {
                    _chapter = value == _allChapters ? null : value;
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeTab(
    BuildContext context,
    PaperTheme t,
    PracticeBank bank,
    PracticeData data,
    String? effectiveChapter,
  ) {
    final summary = buildOverallSummary(bank, data);
    final filtered = effectiveChapter == null
        ? bank.questions
        : bank.questions.where((q) => q.chapter == effectiveChapter).toList();
    final wrongCount = filtered.where((q) {
      return q.isObjective && data.statsFor(bank.id, q.id).wrong > 0;
    }).length;
    final typeCounts = <String, int>{};
    for (final q in filtered) {
      typeCounts[q.typeLabel] = (typeCounts[q.typeLabel] ?? 0) + 1;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        PaperCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('题库进度', style: TextStyle(fontSize: 12, color: t.colors.text2)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(value: '${summary.questionCount}', label: '题目'),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${summary.answeredQuestions}',
                      label: '已作答',
                      color: t.colors.accentStrong,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${summary.wrongQuestions}',
                      label: '错题',
                      color: summary.wrongQuestions > 0 ? t.colors.danger : null,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: summary.subjectiveAttempts > 0
                          ? '${(summary.subjectiveScoreRate * 100).toStringAsFixed(0)}%'
                          : '—',
                      label: '主观得分率',
                      color: t.colors.warning,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _chapterFilter(t, bank, effectiveChapter),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: filtered.isEmpty
                    ? null
                    : () => _startSession(bank, chapter: effectiveChapter),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text('开始练习（${filtered.length} 题）'),
              ),
            ),
          ],
        ),
        if (wrongCount > 0) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _startSession(
              bank,
              chapter: effectiveChapter,
              wrongOnly: true,
            ),
            icon: const Icon(Icons.replay_rounded),
            label: Text('重做错题（$wrongCount 道）'),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          '题型：${typeCounts.entries.map((e) => '${e.key} ${e.value}').join(' · ')}',
          style: TextStyle(fontSize: 12, color: t.colors.hint),
        ),
        if (bank.source.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            '来源：${bank.source}',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          '客观题提交后立即自动判分；主观题由 AI 评分，仅记录得分率，不计入错题统计。',
          style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.hint),
        ),
      ],
    );
  }

  Widget _buildWrongTab(
    BuildContext context,
    PaperTheme t,
    PracticeBank bank,
    PracticeData data,
    String? effectiveChapter,
  ) {
    final wrongQuestions = bank.questions.where((q) {
      if (!q.isObjective) return false;
      if (effectiveChapter != null && q.chapter != effectiveChapter) {
        return false;
      }
      return data.statsFor(bank.id, q.id).wrong > 0;
    }).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        _chapterFilter(t, bank, effectiveChapter),
        const SizedBox(height: 12),
        if (wrongQuestions.isEmpty)
          PaperCard(
            child: Text(
              '当前筛选下还没有错题。错题只记录客观题；主观题不会进入这里。',
              style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text2),
            ),
          )
        else ...[
          FilledButton.icon(
            onPressed: () => _startSession(
              bank,
              chapter: effectiveChapter,
              wrongOnly: true,
            ),
            icon: const Icon(Icons.replay_rounded),
            label: Text('重做这些错题（${wrongQuestions.length} 道）'),
          ),
          const SizedBox(height: 12),
          for (final q in wrongQuestions) ...[
            _WrongQuestionCard(bank: bank, data: data, question: q),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  Widget _buildStatsTab(
    BuildContext context,
    PaperTheme t,
    PracticeBank bank,
    PracticeData data,
    PracticeOverallSummary overall,
  ) {
    final chapters = buildChapterSummaries(bank, data);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        PaperCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('总体统计', style: TextStyle(fontSize: 12, color: t.colors.text2)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      value: overall.attempts == 0
                          ? '—'
                          : '${(overall.accuracy * 100).toStringAsFixed(0)}%',
                      label: '客观正确率',
                      color: t.colors.success,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${overall.wrongQuestions}',
                      label: '错题数',
                      color: t.colors.danger,
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: overall.subjectiveAttempts > 0
                          ? '${(overall.subjectiveScoreRate * 100).toStringAsFixed(0)}%'
                          : '—',
                      label: '主观得分率',
                      color: t.colors.warning,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text('按章节错误分布', style: TextStyle(fontSize: 13, color: t.colors.text2)),
        const SizedBox(height: 8),
        for (final chapter in chapters) ...[
          _ChapterStatRow(summary: chapter),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _exporting
                  ? null
                  : () => _exportCsv(
                        fileName: 'practice_chapter_stats',
                        csv: buildChapterStatsCsv(bank, data),
                        subject: '纸间 · 刷题章节统计',
                      ),
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('导出章节统计 CSV'),
            ),
            OutlinedButton.icon(
              onPressed: _exporting
                  ? null
                  : () => _exportCsv(
                        fileName: 'practice_wrong_questions',
                        csv: buildWrongQuestionsCsv(bank, data),
                        subject: '纸间 · 刷题错题清单',
                      ),
              icon: const Icon(Icons.list_alt_outlined),
              label: const Text('导出错题 CSV'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '错误率 = 错误作答次数 / 客观题作答次数；主观题单独统计得分率，不计入错题。',
          style: TextStyle(fontSize: 12, color: t.colors.hint),
        ),
      ],
    );
  }
}

class _BankError extends StatelessWidget {
  const _BankError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: PaperCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('无法打开题库', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(message, style: TextStyle(color: t.colors.danger)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ),
    );
  }
}

class _WrongQuestionCard extends StatelessWidget {
  const _WrongQuestionCard({
    required this.bank,
    required this.data,
    required this.question,
  });

  final PracticeBank bank;
  final PracticeData data;
  final PracticeQuestion question;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final stats = data.statsFor(bank.id, question.id);
    return PaperCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                question.chapter,
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              Text(
                question.typeLabel,
                style: TextStyle(fontSize: 12, color: t.colors.accentStrong),
              ),
              Text(
                '错 ${stats.wrong} 次',
                style: TextStyle(fontSize: 12, color: t.colors.danger),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(question.stem, style: const TextStyle(fontSize: 14, height: 1.5)),
          const SizedBox(height: 8),
          Text(
            '正确答案：${question.correctAnswerDisplay}',
            style: TextStyle(fontSize: 12, color: t.colors.success),
          ),
          if (stats.lastAnswer.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '上次作答：${stats.lastAnswer}',
              style: TextStyle(fontSize: 12, color: t.colors.text3),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChapterStatRow extends StatelessWidget {
  const _ChapterStatRow({required this.summary});
  final PracticeChapterSummary summary;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final ratio = summary.wrongQuestionRatio.clamp(0.0, 1.0).toDouble();
    final color = Color.lerp(
      t.colors.success,
      t.colors.danger,
      summary.errorRate.clamp(0.0, 1.0).toDouble(),
    )!;
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  summary.chapter,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '错题 ${summary.wrongQuestions} / 客观题 ${summary.objectiveCount}',
                style: TextStyle(fontSize: 12, color: t.colors.text2),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: t.colors.surface3,
              color: color,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '题 ${summary.questionCount} · 已答 ${summary.answeredQuestions} · '
            '错误次数 ${summary.wrongAttempts} · 错误率 '
            '${(summary.errorRate * 100).toStringAsFixed(1)}%',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
          if (summary.subjectiveAttempts > 0) ...[
            const SizedBox(height: 4),
            Text(
              '主观题作答 ${summary.subjectiveAttempts} 次 · 平均得分率 '
              '${(summary.subjectiveScoreRate * 100).toStringAsFixed(1)}%',
              style: TextStyle(fontSize: 12, color: t.colors.warning),
            ),
          ],
        ],
      ),
    );
  }
}
