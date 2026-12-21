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
import 'practice_export.dart';
import 'practice_browse.dart';
import 'practice_models.dart';
import 'practice_stats.dart';
import 'practice_weakness.dart';

import 'package:paper_space/core/widgets/native_text_field.dart';

const _allChapters = '__all__';
const _allTypes = '__all_types__';

class PracticeBankPage extends ConsumerStatefulWidget {
  const PracticeBankPage({super.key, required this.bankId});
  final String bankId;

  @override
  ConsumerState<PracticeBankPage> createState() => _PracticeBankPageState();
}

class _PracticeBankPageState extends ConsumerState<PracticeBankPage> {
  String? _chapter;
  PracticeQuestionType? _wrongType;
  bool _exporting = false;
  bool _shuffle = false;
  bool _unansweredOnly = false;
  final Set<PracticeQuestionType> _types = PracticeQuestionType.values.toSet();
  final Map<String, bool> _aiOverrides = <String, bool>{};
  bool _wrongSelectionMode = false;
  final Set<String> _wrongSelected = <String>{};

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _locateController = TextEditingController();
  String _query = '';
  int? _locateNumber;
  String? _browseChapter;
  PracticeQuestionType? _browseType;

  @override
  void dispose() {
    _searchController.dispose();
    _locateController.dispose();
    super.dispose();
  }

  Future<void> _startSession(
    PracticeBank bank, {
    String? chapter,
    bool wrongOnly = false,
    String? questionId,
    List<String>? questionIds,
    bool resume = false,
    bool shuffle = false,
    bool unansweredOnly = false,
    PracticeWeaknessType? weakness,
    Set<PracticeQuestionType>? types,
    List<String>? aiQuestionIds,
  }) async {
    if (!resume) {
      final data = await ref.read(practiceRepositoryProvider).load();
      if (!mounted) return;
      final active = data.activeSession;
      if (active != null && active.bankId == bank.id) {
        final action = await _askActiveSessionAction(active);
        if (!mounted || action == null) return;
        if (action == 'resume') {
          await context.push('/practice/session/${bank.id}?resume=1');
          if (mounted) ref.invalidate(practiceDataProvider);
          return;
        }
      }
    }
    if (resume) {
      await context.push('/practice/session/${bank.id}?resume=1');
    } else {
      final params = <String, String>{};
      if (chapter != null) params['chapter'] = chapter;
      if (wrongOnly) params['wrong'] = '1';
      if (questionId != null) params['questionId'] = questionId;
      if (questionIds != null && questionIds.isNotEmpty) {
        params['ids'] = questionIds.join(',');
      }
      if (shuffle) params['shuffle'] = '1';
      if (unansweredOnly) params['unanswered'] = '1';
      if (weakness != null) params['weak'] = weakness.wire;
      if (types != null &&
          types.isNotEmpty &&
          types.length < PracticeQuestionType.values.length) {
        params['types'] = types.map((type) => type.wire).join(',');
      }
      if (aiQuestionIds != null) {
        params['ai'] = aiQuestionIds.join(',');
      }
      final query =
          params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';
      await context.push('/practice/session/${bank.id}$query');
    }
    if (!mounted) return;
    ref.invalidate(practiceDataProvider);
  }

  Future<String?> _askActiveSessionAction(PracticeActiveSession active) {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('已有未完成练习'),
        content: Text(
          '上次练习还有 ${active.questionIds.length - active.answeredCount} 题未完成。\n'
          '「继续上次」保留已答题回看；「重新开始」会新建一轮并覆盖断点，历史统计保留。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'resume'),
            child: const Text('继续上次'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'restart'),
            child: const Text('重新开始'),
          ),
        ],
      ),
    );
  }

  List<PracticeQuestion> _practiceAvailable(
    PracticeBank bank,
    PracticeData data,
    String? effectiveChapter,
  ) {
    final filtered = bank.questions.where((q) {
      if (effectiveChapter != null && q.chapter != effectiveChapter) {
        return false;
      }
      return _types.contains(q.type);
    });
    if (!_unansweredOnly) return filtered.toList(growable: false);
    return filtered.where((q) {
      final stats = data.statsFor(bank.id, q.id);
      return !isPracticeQuestionAnswered(q, stats);
    }).toList(growable: false);
  }

  List<String>? _selectedAiQuestionIds(PracticeBank bank) {
    if (_aiOverrides.isEmpty) return null;
    return [
      for (final q in bank.questions)
        if (q.supportsAiGrading && (_aiOverrides[q.id] ?? q.defaultAiGrading))
          q.id,
    ];
  }

  Future<void> _editAiSelection(
    PracticeBank bank,
    PracticeData data,
    String? effectiveChapter,
  ) async {
    final candidates = _practiceAvailable(bank, data, effectiveChapter)
        .where((q) => q.supportsAiGrading)
        .toList(growable: false);
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前练习范围没有可设置 AI 判分的主观题或填空题'),
        ),
      );
      return;
    }
    final selected = await _chooseAiGrading(candidates);
    if (!mounted || selected == null) return;
    setState(() {
      for (final q in candidates) {
        _aiOverrides[q.id] = selected.contains(q.id);
      }
    });
    final selectedCount = _selectedAiQuestionIds(bank)?.length ?? 0;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '已保存 AI 判分选择（本轮已选 $selectedCount 题），点「开始练习」生效',
        ),
      ),
    );
  }

  Future<List<String>?> _chooseAiGrading(List<PracticeQuestion> candidates) {
    final selected = <String>{
      for (final q in candidates)
        if (_aiOverrides[q.id] ?? q.defaultAiGrading) q.id,
    };
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: ConstrainedBox(
            key: const ValueKey('practice-ai-picker'),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '选择使用 AI 判分的题目',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '主观题默认使用，填空题默认不使用；保存后点「开始练习」生效。未勾选的题不发送到云端，做题时仍可逐题切换。',
                    style: TextStyle(
                      fontSize: 12,
                      color: PaperTheme.of(context).colors.hint,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setSheet(() {
                          selected.addAll(candidates.map((q) => q.id));
                        }),
                        child: const Text('全选'),
                      ),
                      TextButton(
                        onPressed: () => setSheet(selected.clear),
                        child: const Text('全不选'),
                      ),
                      const Spacer(),
                      Text(
                        '已选 ${selected.length} / ${candidates.length}',
                        style: TextStyle(
                          fontSize: 12,
                          color: PaperTheme.of(context).colors.hint,
                        ),
                      ),
                    ],
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final q in candidates)
                          CheckboxListTile(
                            key: ValueKey('practice-ai-pick-${q.id}'),
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: selected.contains(q.id),
                            title: Text(
                              q.stem,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              '${q.typeLabel} · ${q.chapter}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onChanged: (value) => setSheet(() {
                              if (value == true) {
                                selected.add(q.id);
                              } else {
                                selected.remove(q.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const ValueKey('practice-ai-confirm'),
                    onPressed: () => Navigator.pop(
                      sheetContext,
                      selected.toList(growable: false),
                    ),
                    child: const Text('保存选择'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openExamSetup(
    PracticeBank bank,
    String? chapter,
    PracticeData data,
  ) async {
    final t = PaperTheme.of(context);
    final active = data.activeExam;
    if (active != null) {
      final sameBank = active.bankId == bank.id;
      final action = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('模拟考进行中'),
          content: Text(
            sameBank
                ? '已答 ${active.answeredCount} / ${active.questionIds.length} 题。'
                    '可以继续本次考试，或放弃并重新组卷。'
                : '另一题库还有未完成的模拟考（已答 ${active.answeredCount} / '
                    '${active.questionIds.length} 题）。开始新考试会替换它。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop('cancel'),
              child: const Text('取消'),
            ),
            if (sameBank)
              TextButton(
                onPressed: () => Navigator.of(context).pop('resume'),
                child: const Text('继续考试'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop('restart'),
              child: const Text('重新组卷'),
            ),
          ],
        ),
      );
      if (!mounted || action == null || action == 'cancel') return;
      if (action == 'resume') {
        await context.push('/practice/exam/${bank.id}?resume=1');
        if (mounted) ref.invalidate(practiceDataProvider);
        return;
      }
    }

    final objectiveCount = bank.questions
        .where(
          (q) => q.isObjective && (chapter == null || q.chapter == chapter),
        )
        .length;
    if (objectiveCount == 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('当前范围没有可考的客观题')));
      return;
    }

    var count = objectiveCount < 20 ? objectiveCount : 20;
    var minutes = 20;
    var shuffle = true;
    final countOptions = <int>{
      10,
      20,
      30,
      50,
      objectiveCount,
    }.where((value) => value > 0 && value <= objectiveCount).toList()
      ..sort();
    final config =
        await showModalBottomSheet<({int count, int minutes, bool shuffle})>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              key: const ValueKey('practice-exam-setup'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '模拟考设置',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${chapter ?? '全部章节'} · 可考客观题 $objectiveCount 道',
                  style: TextStyle(fontSize: 12, color: t.colors.hint),
                ),
                const SizedBox(height: 14),
                Text(
                  '题目数量',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final option in countOptions)
                      ChoiceChip(
                        label: Text('$option 题'),
                        selected: count == option,
                        onSelected: (_) => setSheet(() => count = option),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '限时',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final option in const [10, 20, 30, 45, 60, 0])
                      ChoiceChip(
                        label: Text(option == 0 ? '不限时' : '$option 分钟'),
                        selected: minutes == option,
                        onSelected: (_) => setSheet(() => minutes = option),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('随机抽题'),
                  value: shuffle,
                  onChanged: (value) => setSheet(() => shuffle = value),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('practice-exam-start-button'),
                    onPressed: () => Navigator.of(sheetContext).pop((
                      count: count,
                      minutes: minutes,
                      shuffle: shuffle,
                    )),
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('开始模拟考'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (config == null || !mounted) return;
    final params = <String, String>{
      'count': '${config.count}',
      'minutes': '${config.minutes}',
      'shuffle': config.shuffle ? '1' : '0',
    };
    if (chapter != null) params['chapter'] = chapter;
    await context.push(
      '/practice/exam/${bank.id}?${Uri(queryParameters: params).query}',
    );
    if (mounted) ref.invalidate(practiceDataProvider);
  }

  Future<void> _startExamResume(PracticeBank bank) async {
    await context.push('/practice/exam/${bank.id}?resume=1');
    if (mounted) ref.invalidate(practiceDataProvider);
  }

  Future<void> _abandonExam() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('放弃本次模拟考？'),
        content: const Text('已作答的进度会被清除，不入库考试记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('继续考试'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(practiceRepositoryProvider).clearActiveExam();
    if (mounted) ref.invalidate(practiceDataProvider);
  }

  Future<void> _exportBankJson(PracticeBank bank) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final dir = await getApplicationSupportDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File(p.join(dir.path, 'practice_bank_$stamp.json'));
      await file.writeAsString(buildPracticeBankJson(bank), encoding: utf8);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: '纸间 · 导出题库 JSON',
          text: bank.title,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出题库失败：$e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPrintHtml(
    PracticeBank bank, {
    required bool includeAnswers,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final dir = await getApplicationSupportDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File(p.join(dir.path, 'practice_paper_$stamp.html'));
      await file.writeAsString(
        buildPracticePrintHtml(bank, includeAnswers: includeAnswers),
        encoding: utf8,
      );
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/html')],
          subject: includeAnswers ? '纸间 · 打印版（含答案解析）' : '纸间 · 打印版练习卷',
          text: bank.title,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已生成 HTML 打印版：用浏览器打开后可打印或另存为 PDF')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出打印版失败：$e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _resetStats(PracticeBank bank) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重置本题库统计？'),
        content: const Text('将清空作答次数、错题、得分率和断点，题目本身保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('重置'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(practiceRepositoryProvider).resetBankStats(bank.id);
      if (!mounted) return;
      ref.invalidate(practiceDataProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已重置统计')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('重置失败：$e')));
    }
  }

  Future<void> _showExamRecord(
    PracticeBank bank,
    PracticeExamRecord record,
  ) async {
    final wrongIds = record.results
        .where((result) => !result.correct)
        .map((result) => result.questionId)
        .toList(growable: false);
    final redo = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final t = PaperTheme.of(sheetContext);
        return SafeArea(
          child: ConstrainedBox(
            key: const ValueKey('exam-record-sheet'),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '模拟考记录',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    '${record.bankTitle}${record.chapter == null ? '' : ' · ${record.chapter}'}'
                    ' · 得分率 ${(record.scoreRate * 100).toStringAsFixed(0)}%'
                    ' · 答对 ${record.correct}/${record.total} · 未作答 ${record.unanswered}'
                    '${record.autoSubmitted ? ' · 自动交卷' : ''}\n'
                    '交卷：${_formatExamTime(record.submittedAt)} · 用时 ${(record.durationMs / 1000).round()} 秒',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.6,
                      color: t.colors.hint,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    itemCount: record.results.length,
                    itemBuilder: (context, index) {
                      final result = record.results[index];
                      final question = bank.questionById(result.questionId);
                      final label = result.correct
                          ? '正确'
                          : (result.answered ? '错误' : '未作答');
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '第 ${index + 1} 题 · $label · ${result.chapter}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: result.correct
                                    ? t.colors.success
                                    : t.colors.danger,
                              ),
                            ),
                            if (question != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                question.stem,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              result.answered
                                  ? '你的答案：${result.userAnswer}'
                                  : '未作答',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.text2,
                              ),
                            ),
                            if (question != null)
                              Text(
                                '正确答案：${question.correctAnswerDisplay}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.colors.success,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                if (wrongIds.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: OutlinedButton.icon(
                      key: const ValueKey('exam-record-redo'),
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: Text('重练本次错题（${wrongIds.length}）'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (redo == true && mounted) {
      await _startSession(bank, questionIds: wrongIds);
    }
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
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
        length: 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: bank.title,
              subtitle: '${bank.questions.length} 题 · ${chapters.length} 章节 · '
                  '错题 ${overall.totalWrongQuestions} 道',
              showBack: true,
              actions: [
                IconButton(
                  key: const ValueKey('practice-ai-select-button'),
                  tooltip: '选择 AI 判分题目',
                  onPressed: () =>
                      _editAiSelection(bank, data, effectiveChapter),
                  icon: const Icon(Icons.auto_awesome_outlined),
                ),
                IconButton(
                  tooltip: '导出题库 JSON',
                  onPressed: _exporting ? null : () => _exportBankJson(bank),
                  icon: const Icon(Icons.ios_share_outlined),
                ),
                PopupMenuButton<String>(
                  tooltip: '打印 / PDF 导出',
                  enabled: !_exporting,
                  icon: const Icon(Icons.print_outlined),
                  onSelected: (value) => _exportPrintHtml(
                    bank,
                    includeAnswers: value == 'answers',
                  ),
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'paper',
                      child: ListTile(
                        leading: Icon(Icons.description_outlined),
                        title: Text('打印版（不含答案）'),
                        subtitle: Text('浏览器打开后打印 / 存为 PDF'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'answers',
                      child: ListTile(
                        leading: Icon(Icons.fact_check_outlined),
                        title: Text('打印版（含答案解析）'),
                        subtitle: Text('含答案、评分要点与解析'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  tooltip: '重置统计',
                  onPressed: () => _resetStats(bank),
                  icon: const Icon(Icons.restart_alt),
                ),
              ],
            ),
            const TabBar(
              tabs: [
                Tab(text: '练习'),
                Tab(text: '错题'),
                Tab(text: '统计'),
                Tab(text: '题库'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildPracticeTab(context, t, bank, data, effectiveChapter),
                  _buildWrongTab(
                    context,
                    t,
                    bank,
                    data,
                    effectiveChapter,
                    _wrongType,
                  ),
                  _buildStatsTab(context, t, bank, data, overall),
                  _buildBrowseTab(context, t, bank, data),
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

  Widget _typeFilter(PaperTheme t, PracticeQuestionType? selected) {
    return PaperCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Row(
        children: [
          Icon(Icons.category_outlined, size: 18, color: t.colors.text3),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selected?.wire ?? _allTypes,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(value: _allTypes, child: Text('全部题型')),
                  for (final type in PracticeQuestionType.values)
                    DropdownMenuItem(value: type.wire, child: Text(type.label)),
                ],
                onChanged: (value) {
                  setState(() {
                    _wrongType = value == _allTypes
                        ? null
                        : parsePracticeQuestionType(value);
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
    final filtered = bank.questions.where((q) {
      if (effectiveChapter != null && q.chapter != effectiveChapter) {
        return false;
      }
      return _types.contains(q.type);
    }).toList(growable: false);
    final shuffleOptions = ref.watch(optionShuffleProvider).valueOrNull ?? true;
    final available = _practiceAvailable(bank, data, effectiveChapter);
    final wrongCount = filtered.where((q) {
      final stats = data.statsFor(bank.id, q.id);
      return isPracticeWrongQuestion(q, stats);
    }).length;
    final active =
        data.activeSession?.bankId == bank.id ? data.activeSession : null;
    final activeExam =
        data.activeExam?.bankId == bank.id ? data.activeExam : null;
    final objectivePool = filtered.where((q) => q.isObjective).length;
    final weakness = buildPracticeWeaknessSummaries(
      bank,
      data,
      chapter: effectiveChapter,
    );
    final weakTotal = weakness.fold<int>(0, (sum, item) => sum + item.count);
    final examHistory = data.examHistory
        .where((record) => record.bankId == bank.id)
        .take(3)
        .toList(growable: false);
    final typeCounts = <String, int>{};
    for (final q in filtered) {
      typeCounts[q.typeLabel] = (typeCounts[q.typeLabel] ?? 0) + 1;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        if (active != null) ...[
          PaperCard(
            color: t.colors.accentSoft,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '上次练习进行中 · 已答 ${active.answeredCount} / ${active.questionIds.length}',
                  style: TextStyle(fontSize: 13, color: t.colors.accentStrong),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => _startSession(bank, resume: true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('继续上次练习'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (activeExam != null) ...[
          PaperCard(
            color: t.colors.warning.withValues(alpha: 0.10),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '上次模拟考进行中 · 已答 ${activeExam.answeredCount} / '
                  '${activeExam.questionIds.length}',
                  style: TextStyle(fontSize: 13, color: t.colors.warning),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _startExamResume(bank),
                        icon: const Icon(Icons.timer_outlined),
                        label: const Text('继续模拟考'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _abandonExam(),
                      child: const Text('放弃'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        PaperCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '题库进度',
                style: TextStyle(fontSize: 12, color: t.colors.text2),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      value: '${summary.questionCount}',
                      label: '题目',
                    ),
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
                      value: '${summary.totalWrongQuestions}',
                      label: '错题',
                      color: summary.totalWrongQuestions > 0
                          ? t.colors.danger
                          : null,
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
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final type in PracticeQuestionType.values)
              FilterChip(
                key: ValueKey('practice-type-${type.wire}'),
                label: Text(type.label),
                selected: _types.contains(type),
                onSelected: (value) => setState(() {
                  if (value) {
                    _types.add(type);
                  } else {
                    _types.remove(type);
                  }
                  _wrongSelected.clear();
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilterChip(
              key: const ValueKey('practice-option-shuffle'),
              label: const Text('选项随机'),
              selected: shuffleOptions,
              onSelected: (value) async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref
                      .read(optionShuffleProvider.notifier)
                      .setEnabled(value);
                } catch (e) {
                  if (!mounted) return;
                  messenger.showSnackBar(
                    SnackBar(content: Text('保存选项随机设置失败：$e')),
                  );
                }
              },
            ),
            FilterChip(
              label: const Text('随机顺序'),
              selected: _shuffle,
              onSelected: (value) => setState(() => _shuffle = value),
            ),
            FilterChip(
              label: const Text('只练未做'),
              selected: _unansweredOnly,
              onSelected: (value) => setState(() => _unansweredOnly = value),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: available.isEmpty
                    ? null
                    : () => _startSession(
                          bank,
                          chapter: effectiveChapter,
                          types: Set.unmodifiable(_types),
                          shuffle: _shuffle,
                          unansweredOnly: _unansweredOnly,
                          aiQuestionIds: _selectedAiQuestionIds(bank),
                        ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text('开始练习（${available.length} 题）'),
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
              types: _types,
            ),
            icon: const Icon(Icons.replay_rounded),
            label: Text('重做错题（$wrongCount 道）'),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('practice-start-exam'),
          onPressed: objectivePool == 0
              ? null
              : () => _openExamSetup(bank, effectiveChapter, data),
          icon: const Icon(Icons.timer_outlined),
          label: const Text('模拟考（限时组卷）'),
        ),
        if (weakTotal > 0) ...[
          const SizedBox(height: 16),
          PaperCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '薄弱题分布（$weakTotal）',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final item in weakness)
                      if (item.count > 0)
                        Tooltip(
                          message: item.type.description,
                          child: ActionChip(
                            key: ValueKey('practice-weak-${item.type.wire}'),
                            label: Text('${item.type.label} ${item.count}'),
                            onPressed: () => _startSession(
                              bank,
                              chapter: effectiveChapter,
                              weakness: item.type,
                              types: _types,
                            ),
                          ),
                        ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '点按分类只练该类错题；分类只看本机作答统计。',
                  style: TextStyle(fontSize: 12, color: t.colors.hint),
                ),
              ],
            ),
          ),
        ],
        if (examHistory.isNotEmpty) ...[
          const SizedBox(height: 16),
          PaperCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '最近模拟考',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 6),
                for (final record in examHistory)
                  InkWell(
                    key: ValueKey('practice-exam-record-${record.id}'),
                    onTap: () => _showExamRecord(bank, record),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${record.correct}/${record.total} 题 · '
                              '${(record.scoreRate * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          Text(
                            _formatExamTime(record.submittedAt),
                            style: TextStyle(
                              fontSize: 12,
                              color: t.colors.hint,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: t.colors.hint,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('practice-export-exam-history'),
                    onPressed: _exporting
                        ? null
                        : () => _exportCsv(
                              fileName: 'practice_exam_history',
                              csv: buildExamHistoryCsv(data, bankId: bank.id),
                              subject: '纸间 · 模拟考记录',
                            ),
                    icon: const Icon(Icons.table_chart_outlined, size: 18),
                    label: const Text('导出模拟考记录 CSV'),
                  ),
                ),
              ],
            ),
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
          '客观题提交后立即按标准答案判分；主观题与启用 AI 判分的填空题按得分率评分，低于 60% 进入主观/AI 错题本。',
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
    PracticeQuestionType? wrongType,
  ) {
    int lastWrongTime(PracticeQuestionStats stats) {
      final objective = stats.lastWrongAt ?? 0;
      final subjective = stats.lastSubjectiveAt ?? 0;
      return objective > subjective ? objective : subjective;
    }

    final wrongQuestions = bank.questions.where((q) {
      if (effectiveChapter != null && q.chapter != effectiveChapter) {
        return false;
      }
      if (wrongType != null && q.type != wrongType) return false;
      return isPracticeWrongQuestion(q, data.statsFor(bank.id, q.id));
    }).toList()
      ..sort((a, b) {
        final sa = data.statsFor(bank.id, a.id);
        final sb = data.statsFor(bank.id, b.id);
        final byTime = lastWrongTime(sb).compareTo(lastWrongTime(sa));
        if (byTime != 0) return byTime;
        final byWrong = (sb.wrong + sb.subjectiveAttempts).compareTo(
          sa.wrong + sa.subjectiveAttempts,
        );
        if (byWrong != 0) return byWrong;
        return b.id.compareTo(a.id);
      });
    final qualifiedIds = wrongQuestions
        .where((q) {
          final stats = data.statsFor(bank.id, q.id);
          return isLowScoreWrongQuestion(q, stats) &&
              stats.subjectiveRemovalRecommended;
        })
        .map((q) => q.id)
        .toList(growable: false);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        _chapterFilter(t, bank, effectiveChapter),
        const SizedBox(height: 8),
        _typeFilter(t, wrongType),
        const SizedBox(height: 12),
        if (wrongQuestions.isEmpty)
          PaperCard(
            child: Text(
              '当前筛选下还没有错题。客观题答错、主观题或启用 AI 判分的填空题得分率低于 60% 会进入这里。',
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: t.colors.text2,
              ),
            ),
          )
        else ...[
          FilledButton.icon(
            onPressed: () => _startSession(
              bank,
              chapter: effectiveChapter,
              wrongOnly: true,
              types: wrongType == null
                  ? const <PracticeQuestionType>{}
                  : {wrongType},
            ),
            icon: const Icon(Icons.replay_rounded),
            label: Text('重做这些错题（${wrongQuestions.length} 道）'),
          ),
          if (qualifiedIds.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('practice-wrong-clear-qualified'),
              onPressed: () => _clearWrongQuestions(bank.id, qualifiedIds),
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: Text('一键移出已达标题目（${qualifiedIds.length}）'),
            ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('practice-wrong-select-mode'),
              onPressed: () => setState(() {
                _wrongSelectionMode = !_wrongSelectionMode;
                _wrongSelected.clear();
              }),
              icon: Icon(
                _wrongSelectionMode
                    ? Icons.close_rounded
                    : Icons.checklist_rounded,
                size: 18,
              ),
              label: Text(_wrongSelectionMode ? '退出多选' : '多选移出'),
            ),
          ),
          if (_wrongSelectionMode)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('practice-wrong-clear-selected'),
                      onPressed: _wrongSelected.isEmpty
                          ? null
                          : () => _clearWrongQuestions(
                                bank.id,
                                _wrongSelected.toList(growable: false),
                              ),
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      label: Text('移出所选（${_wrongSelected.length}）'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(() {
                      _wrongSelected.clear();
                      _wrongSelectionMode = false;
                    }),
                    child: const Text('取消'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          for (final q in wrongQuestions) ...[
            _WrongQuestionCard(
              bank: bank,
              data: data,
              question: q,
              selectable: _wrongSelectionMode,
              selected: _wrongSelected.contains(q.id),
              onToggleSelected: () => setState(() {
                if (!_wrongSelected.add(q.id)) {
                  _wrongSelected.remove(q.id);
                }
              }),
              onMastered: () async {
                await ref
                    .read(practiceRepositoryProvider)
                    .setWrongCleared(bank.id, q.id, cleared: true);
                if (!mounted) return;
                ref.invalidate(practiceDataProvider);
              },
              onRedo: () => _startSession(bank, questionId: q.id),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  Future<void> _clearWrongQuestions(
    String bankId,
    Iterable<String> questionIds,
  ) async {
    final ids = questionIds.toSet();
    if (ids.isEmpty) return;
    try {
      await ref
          .read(practiceRepositoryProvider)
          .setWrongClearedMany(bankId, ids, cleared: true);
      if (!mounted) return;
      setState(() {
        _wrongSelected.removeAll(ids);
        if (_wrongSelected.isEmpty) _wrongSelectionMode = false;
      });
      ref.invalidate(practiceDataProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已移出 ${ids.length} 道错题')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('移出错题失败：$e')));
    }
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
              Text(
                '总体统计',
                style: TextStyle(fontSize: 12, color: t.colors.text2),
              ),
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
                      value: '${overall.totalWrongQuestions}',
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
          _ChapterStatRow(
            summary: chapter,
            onPractice: () => _startSession(bank, chapter: chapter.chapter),
          ),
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
          '错误率 = 错误作答次数 / 客观题作答次数；主观题与 AI 判分填空题按得分率单独统计，低于 60% 进入错题本。',
          style: TextStyle(fontSize: 12, color: t.colors.hint),
        ),
      ],
    );
  }

  void _applyLocate(PracticeBank bank) {
    final number = parsePracticeQuestionNumber(
      _locateController.text,
      total: bank.questions.length,
    );
    if (number == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('题号需在 1–${bank.questions.length} 之间，例如 12 或 #12'),
        ),
      );
      return;
    }
    setState(() => _locateNumber = number);
  }

  Widget _buildBrowseTab(
    BuildContext context,
    PaperTheme t,
    PracticeBank bank,
    PracticeData data,
  ) {
    final chapters = bank.chapterList;
    final effectiveChapter =
        _browseChapter != null && chapters.contains(_browseChapter)
            ? _browseChapter
            : null;
    final effectiveLocate = _locateNumber != null &&
            _locateNumber! >= 1 &&
            _locateNumber! <= bank.questions.length
        ? _locateNumber
        : null;
    final hits = searchPracticeBank(
      bank,
      query: _query,
      chapter: effectiveChapter,
      type: _browseType,
      locateNumber: effectiveLocate,
    );
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NativeTextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索题干、选项、解析、答案…',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除搜索',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 8),
              NativeTextField(
                controller: _locateController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.go,
                decoration: InputDecoration(
                  hintText: '按题号定位，如 12 / #12',
                  prefixIcon: const Icon(Icons.tag),
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: '定位题号',
                    onPressed: () => _applyLocate(bank),
                    icon: const Icon(Icons.my_location),
                  ),
                ),
                onSubmitted: (_) => _applyLocate(bank),
              ),
              if (effectiveLocate != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text('第 $effectiveLocate 题'),
                    onDeleted: () {
                      _locateController.clear();
                      setState(() => _locateNumber = null);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: effectiveChapter ?? _allChapters,
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(
                            value: _allChapters,
                            child: Text('全部章节'),
                          ),
                          for (final chapter in chapters)
                            DropdownMenuItem(
                              value: chapter,
                              child: Text(
                                chapter,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _browseChapter =
                                value == _allChapters ? null : value;
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _browseType?.wire ?? _allTypes,
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(
                            value: _allTypes,
                            child: Text('全部题型'),
                          ),
                          for (final type in PracticeQuestionType.values)
                            DropdownMenuItem(
                              value: type.wire,
                              child: Text(type.label),
                            ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _browseType = value == _allTypes
                                ? null
                                : parsePracticeQuestionType(value);
                          });
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '找到 ${hits.length} / ${bank.questions.length} 题',
                style: TextStyle(fontSize: 12, color: t.colors.text3),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
    if (hits.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          header,
          PaperCard(
            child: Text(
              '没有匹配的题目，换个关键词或清除筛选。',
              style: TextStyle(fontSize: 13, color: t.colors.text2),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      itemCount: hits.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return header;
        final hit = hits[index - 1];
        final q = hit.question;
        final stats = data.statsFor(bank.id, q.id);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PaperCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            onTap: () => _showBrowseDetail(context, t, bank, data, hit),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: t.colors.accentSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '#${hit.number}',
                    style: TextStyle(
                      fontSize: 12,
                      color: t.colors.accentStrong,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        q.stem,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, height: 1.45),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${q.typeLabel} · ${q.chapter}'
                        '${stats.attempts > 0 ? ' · 已答 ${stats.attempts}' : ''}'
                        '${q.isObjective && stats.wrong > 0 && !stats.wrongCleared ? ' · 错 ${stats.wrong}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: t.colors.hint),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '练这题',
                  onPressed: () => _startSession(bank, questionId: q.id),
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showBrowseDetail(
    BuildContext context,
    PaperTheme t,
    PracticeBank bank,
    PracticeData data,
    PracticeSearchHit hit,
  ) {
    final q = hit.question;
    final stats = data.statsFor(bank.id, q.id);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.82,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Text(
                '第 ${hit.number} 题 · ${q.typeLabel} · ${q.chapter}',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const SizedBox(height: 8),
              Text(q.stem, style: const TextStyle(fontSize: 15, height: 1.6)),
              if (q.options.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (var i = 0; i < q.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${String.fromCharCode(65 + i)}. ${q.options[i]}',
                      style: const TextStyle(fontSize: 14, height: 1.5),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Text(
                '正确答案：${q.correctAnswerDisplay}',
                style: TextStyle(
                  fontSize: 13,
                  color: t.colors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (q.explanation.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '解析：${q.explanation}',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: t.colors.text2,
                  ),
                ),
              ],
              if (stats.attempts > 0 || stats.subjectiveAttempts > 0) ...[
                const SizedBox(height: 8),
                Text(
                  q.isObjective
                      ? '已答 ${stats.attempts} 次 · 对 ${stats.correct} · 错 ${stats.wrong}'
                      : '已作答 ${stats.subjectiveAttempts} 次 · 平均得分率 ${(stats.subjectiveScoreRate * 100).toStringAsFixed(1)}%',
                  style: TextStyle(fontSize: 12, color: t.colors.text3),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  _startSession(bank, questionId: q.id);
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('练这题'),
              ),
            ],
          ),
        ),
      ),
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
    this.selectable = false,
    this.selected = false,
    this.onToggleSelected,
    required this.onMastered,
    required this.onRedo,
  });

  final PracticeBank bank;
  final PracticeData data;
  final PracticeQuestion question;
  final bool selectable;
  final bool selected;
  final VoidCallback? onToggleSelected;
  final VoidCallback onMastered;
  final VoidCallback onRedo;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final stats = data.statsFor(bank.id, question.id);
    final objectiveWrong = isObjectiveWrongQuestion(question, stats);
    final lowScoreWrong = isLowScoreWrongQuestion(question, stats);
    final recommended = lowScoreWrong && stats.subjectiveRemovalRecommended;
    final lastAnswer = lowScoreWrong
        ? (stats.lastSubjectiveAnswer.isNotEmpty
            ? stats.lastSubjectiveAnswer
            : stats.lastAnswer)
        : stats.lastAnswer;
    final reference = lowScoreWrong
        ? (question.referenceAnswer.isEmpty
            ? question.correctAnswerDisplay
            : question.referenceAnswer)
        : question.correctAnswerDisplay;
    return PaperCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (selectable)
            Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (_) => onToggleSelected?.call(),
                ),
                Text(
                  '选择本题',
                  style: TextStyle(fontSize: 12, color: t.colors.hint),
                ),
              ],
            ),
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
              if (objectiveWrong)
                Text(
                  '错 ${stats.wrong} 次',
                  style: TextStyle(fontSize: 12, color: t.colors.danger),
                ),
              if (lowScoreWrong)
                Text(
                  '最近 ${stats.lastSubjectiveScore?.toStringAsFixed(1) ?? '?'} / '
                  '${stats.lastSubjectiveMax?.toStringAsFixed(1) ?? '?'} '
                  '（${(stats.lastSubjectiveScoreRate * 100).toStringAsFixed(0)}%）',
                  style: TextStyle(fontSize: 12, color: t.colors.warning),
                ),
            ],
          ),
          if (recommended) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.check_circle, size: 16, color: t.colors.success),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '最新得分已达到 60%，建议手动移出错题本',
                    style: TextStyle(fontSize: 12, color: t.colors.success),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            question.stem,
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 8),
          Text(
            lowScoreWrong ? '参考答案：$reference' : '正确答案：$reference',
            style: TextStyle(fontSize: 12, color: t.colors.success),
          ),
          if (lowScoreWrong && stats.lastSubjectiveFeedback.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '最近反馈：${stats.lastSubjectiveFeedback}',
              style: TextStyle(fontSize: 12, color: t.colors.text2),
            ),
          ],
          if (lastAnswer.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '上次作答：$lastAnswer',
              style: TextStyle(fontSize: 12, color: t.colors.text3),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: onRedo,
                icon: const Icon(Icons.replay_rounded, size: 16),
                label: const Text('重做本题'),
              ),
              TextButton.icon(
                onPressed: onMastered,
                icon: const Icon(Icons.check_circle_outline, size: 16),
                label: const Text('移出错题本'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChapterStatRow extends StatelessWidget {
  const _ChapterStatRow({required this.summary, required this.onPractice});
  final PracticeChapterSummary summary;
  final VoidCallback onPractice;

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
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '错题 ${summary.totalWrongQuestions}（客观 ${summary.wrongQuestions} / '
                '主观AI ${summary.subjectiveWrongQuestions}）',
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
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onPractice,
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: const Text('练习本章'),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatExamTime(int milliseconds) {
  if (milliseconds <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.month}-${d.day} ${two(d.hour)}:${two(d.minute)}';
}
