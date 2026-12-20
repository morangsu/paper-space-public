import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/option_order.dart';
import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'practice_grade.dart';
import 'practice_models.dart';
import 'practice_repository.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// 模拟考：按题库/章节抽客观题、限时作答、统一交卷与成绩报告。
///
/// 与普通刷题分开保存未完成会话（[PracticeData.activeExam]），不会覆盖
/// 普通练习的断点；交卷时通过仓储一次性更新题目统计并写入考试记录。
class PracticeExamPage extends ConsumerStatefulWidget {
  const PracticeExamPage({
    super.key,
    required this.bankId,
    this.chapter,
    this.count = 20,
    this.timeLimitMinutes = 20,
    this.shuffle = true,
    this.resume = false,
    this.now,
  });

  final String bankId;
  final String? chapter;
  final int count;
  final int timeLimitMinutes;
  final bool shuffle;
  final bool resume;

  /// 测试可注入的毫秒时钟；生产为空时使用 UTC 当前时间。
  final int Function()? now;

  @override
  ConsumerState<PracticeExamPage> createState() => _PracticeExamPageState();
}

class _PracticeExamPageState extends ConsumerState<PracticeExamPage> {
  bool _loading = true;
  bool _error = false;
  String? _errorText;
  bool _finished = false;
  bool _submitting = false;
  bool _allowExit = false;
  bool _shuffleOptions = true;

  PracticeRepository? _repo;
  PracticeBank? _bank;
  PracticeExamSession? _session;
  List<PracticeQuestion> _questions = const [];
  Map<String, PracticeExamAnswer> _answers = {};
  PracticeExamRecord? _record;

  List<TextEditingController> _fillControllers = [];
  Timer? _timer;
  Timer? _saveTimer;

  int get _index => _session?.index ?? 0;
  PracticeQuestion get _question => _questions[_index];
  int get _answeredCount => _answers.values.where((a) => !a.isEmpty).length;

  int _nowMs() =>
      widget.now?.call() ?? DateTime.now().toUtc().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _saveTimer?.cancel();
    _flushPersist();
    _disposeFillControllers();
    super.dispose();
  }

  void _disposeFillControllers() {
    for (final controller in _fillControllers) {
      controller.dispose();
    }
    _fillControllers = [];
  }

  Future<void> _load() async {
    try {
      final repo = ref.read(practiceRepositoryProvider);
      _repo = repo;
      final data = await repo.load();
      final bank = data.bankById(widget.bankId);
      if (bank == null) throw StateError('题库不存在，可能已被删除');
      _shuffleOptions = true;
      try {
        _shuffleOptions = await ref.read(optionShuffleProvider.future);
      } catch (_) {
        // 设置读取失败时沿用默认开，不阻断考试。
      }

      PracticeExamSession? session;
      if (widget.resume) {
        final saved = data.activeExam;
        if (saved != null && saved.bankId == bank.id) {
          final existing = {for (final q in bank.questions) q.id: q};
          final ids = saved.questionIds
              .where(existing.containsKey)
              .toList(growable: false);
          if (ids.isNotEmpty) {
            session = PracticeExamSession(
              bankId: saved.bankId,
              questionIds: ids,
              index: saved.index.clamp(0, ids.length - 1),
              chapter: saved.chapter,
              startedAt: saved.startedAt,
              timeLimitMs: saved.timeLimitMs,
              optionSeed: saved.optionSeed > 0 ? saved.optionSeed : _newSeed(),
              answers: {
                for (final entry in saved.answers.entries)
                  if (existing.containsKey(entry.key)) entry.key: entry.value,
              },
            );
          }
        }
        if (session == null) {
          throw StateError('没有可继续的模拟考');
        }
      } else {
        var pool = bank.questions
            .where(
              (q) =>
                  q.isObjective &&
                  (widget.chapter == null || q.chapter == widget.chapter),
            )
            .toList(growable: false);
        if (pool.isEmpty) {
          throw StateError('当前范围没有可考的客观题');
        }
        if (widget.shuffle) {
          pool = List<PracticeQuestion>.of(pool)..shuffle(Random());
        }
        final requested = widget.count <= 0 ? pool.length : widget.count;
        final take = requested < pool.length ? requested : pool.length;
        session = PracticeExamSession(
          bankId: bank.id,
          questionIds: [for (final q in pool.take(take)) q.id],
          index: 0,
          chapter: widget.chapter,
          startedAt: _nowMs(),
          timeLimitMs: widget.timeLimitMinutes > 0
              ? widget.timeLimitMinutes * 60 * 1000
              : 0,
          optionSeed: _newSeed(),
        );
        await repo.saveActiveExam(session);
      }

      final examSession = session;
      final byId = {for (final q in bank.questions) q.id: q};
      final questions = [
        for (final id in examSession.questionIds)
          if (byId[id] != null) byId[id]!,
      ];
      if (questions.isEmpty) throw StateError('模拟考题目已不存在');
      _bank = bank;
      _session = examSession;
      _questions = questions;
      _answers = Map<String, PracticeExamAnswer>.from(examSession.answers);
      _finished = false;
      _prepareQuestion();
      if (!mounted) return;
      setState(() => _loading = false);
      _startTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
        _errorText = '$e';
      });
    }
  }

  int _newSeed() {
    final value = Random().nextInt(0x7FFFFFFF);
    return value == 0 ? 1 : value;
  }

  void _prepareQuestion() {
    _disposeFillControllers();
    if (_questions.isEmpty) return;
    final q = _questions[_index];
    if (q.type != PracticeQuestionType.fill) return;
    final saved = _answers[q.id]?.fillInputs ?? const <String>[];
    _fillControllers = [
      for (var i = 0; i < q.blanks.length; i++)
        TextEditingController(text: i < saved.length ? saved[i] : ''),
    ];
  }

  void _startTimer() {
    _timer?.cancel();
    final session = _session;
    if (session == null) return;
    if (session.timeLimitMs <= 0) return;
    final remaining = _remainingMs(session);
    if (remaining <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _submitExam(auto: true);
      });
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _finished || _submitting) return;
      if (_remainingMs(session) <= 0) {
        _timer?.cancel();
        _submitExam(auto: true);
      } else {
        setState(() {});
      }
    });
  }

  int _remainingMs(PracticeExamSession session) =>
      session.startedAt + session.timeLimitMs - _nowMs();

  void _schedulePersist() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _flushPersist();
    });
  }

  void _flushPersist() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final repo = _repo;
    final session = _session;
    if (repo == null || session == null || _finished || _submitting) return;
    final snapshot = session.copyWith(
      index: _index,
      answers: Map<String, PracticeExamAnswer>.unmodifiable(_answers),
    );
    // 持久化失败不打断作答；题库页的「继续模拟考」可能落后一步，但不会丢命。
    unawaited(repo.saveActiveExam(snapshot).catchError((Object _) {}));
  }

  void _goTo(int index) {
    if (index < 0 || index >= _questions.length) return;
    _syncFillAnswer();
    _flushPersist();
    setState(() {
      _session = _session!.copyWith(index: index);
      _prepareQuestion();
    });
    _schedulePersist();
  }

  void _next() {
    if (_index < _questions.length - 1) _goTo(_index + 1);
  }

  void _previous() {
    if (_index > 0) _goTo(_index - 1);
  }

  List<int> _optionOrder(PracticeQuestion q) {
    final options = q.type == PracticeQuestionType.judge
        ? const ['正确', '错误']
        : q.options;
    return optionDisplayOrder(
      options: options,
      seed: '${_session?.optionSeed ?? 0}:${q.id}',
      enabled: _shuffleOptions && q.type != PracticeQuestionType.judge,
    );
  }

  void _updateAnswer(PracticeExamAnswer answer) {
    final q = _question;
    setState(() {
      _answers = {..._answers, q.id: answer};
    });
    _schedulePersist();
  }

  void _toggleOption(PracticeQuestion q, int original) {
    final current = _answers[q.id] ?? const PracticeExamAnswer();
    final selected = current.selectedOptions.toSet();
    if (q.type == PracticeQuestionType.multiple) {
      if (!selected.add(original)) selected.remove(original);
    } else {
      selected
        ..clear()
        ..add(original);
    }
    _updateAnswer(
      PracticeExamAnswer(
        selectedOptions: selected.toList()..sort(),
        fillInputs: current.fillInputs,
      ),
    );
  }

  void _syncFillAnswer() {
    if (_questions.isEmpty) return;
    final q = _question;
    if (q.type != PracticeQuestionType.fill) return;
    final values = [for (final c in _fillControllers) c.text];
    final current = _answers[q.id] ?? const PracticeExamAnswer();
    if (current.selectedOptions.isEmpty &&
        _sameStrings(current.fillInputs, values)) {
      return;
    }
    setState(() {
      _answers = {
        ..._answers,
        q.id: PracticeExamAnswer(
          selectedOptions: current.selectedOptions,
          fillInputs: values,
        ),
      };
    });
  }

  bool _sameStrings(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _showAnswerCard() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '答题卡',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Text(
                    '已答 $_answeredCount / ${_questions.length}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _questions.length; i++)
                        _answerCardChip(sheetContext, i),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) _goTo(picked);
  }

  Widget _answerCardChip(BuildContext sheetContext, int index) {
    final t = PaperTheme.of(context);
    final q = _questions[index];
    final answered = !(_answers[q.id]?.isEmpty ?? true);
    final current = index == _index;
    final background = current
        ? t.colors.accent
        : answered
        ? t.colors.success.withValues(alpha: 0.18)
        : t.colors.surface2;
    final foreground = current
        ? t.colors.onAccent
        : answered
        ? t.colors.success
        : t.colors.text2;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.of(sheetContext).pop(index),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: current ? t.colors.accent : t.colors.border,
          ),
        ),
        child: Text(
          '${index + 1}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
      ),
    );
  }

  Future<void> _submitExam({bool auto = false}) async {
    if (_submitting || _finished || _session == null) return;
    if (!auto) {
      final unanswered = _questions.length - _answeredCount;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('交卷？'),
          content: Text(
            unanswered > 0
                ? '还有 $unanswered 题未作答，未作答按答错计入本次考试统计。'
                : '已答完所有题目，确认交卷并查看成绩？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('继续作答'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('确认交卷'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || _submitting || _finished) return;
    }
    _syncFillAnswer();
    setState(() => _submitting = true);
    _timer?.cancel();
    _saveTimer?.cancel();
    try {
      final snapshot = _session!.copyWith(
        index: _index,
        answers: Map<String, PracticeExamAnswer>.unmodifiable(_answers),
      );
      final record = await _repo!.submitExam(
        session: snapshot,
        submittedAt: _nowMs(),
        autoSubmitted: auto,
      );
      if (!mounted) return;
      setState(() {
        _record = record;
        _finished = true;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('交卷失败：$e')));
      // 时间已到但交卷失败时不要立即重试，否则会自动交卷失败循环刷屏；
      // 保留当前页面，用户可点「交卷」手动重试。
      final session = _session;
      if (session != null && _remainingMs(session) > 0) _startTimer();
    }
  }

  Widget _withPopGuard(Widget child) {
    return PopScope(
      canPop: _finished || _allowExit,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('退出模拟考？'),
            content: const Text('作答进度会自动保存，可在题库页继续本次模拟考；计时不会暂停。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('继续考试'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('退出并保留进度'),
              ),
            ],
          ),
        );
        if (ok == true && mounted) {
          _flushPersist();
          setState(() => _allowExit = true);
          Navigator.of(context).pop();
        }
      },
      child: child,
    );
  }

  String _clockText() {
    final session = _session!;
    if (session.timeLimitMs <= 0) return '不限时';
    final remaining = _remainingMs(session).clamp(0, session.timeLimitMs);
    final totalSeconds = (remaining / 1000).ceil();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    if (_loading) {
      return Scaffold(
        backgroundColor: t.colors.bg,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error || _session == null) {
      return Scaffold(
        backgroundColor: t.colors.bg,
        body: Stack(
          children: [
            const Positioned.fill(child: PaperNoise()),
            SafeArea(
              child: ContentWidth(
                child: Column(
                  children: [
                    const PageHeader(title: '模拟考', showBack: true),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: PaperCard(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_errorText ?? '模拟考无法开始'),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: () => context.pop(),
                                  child: const Text('返回题库'),
                                ),
                              ],
                            ),
                          ),
                        ),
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
    if (_finished && _record != null) return _buildResult(context, t, _record!);
    final q = _question;
    final session = _session!;
    final bankTitle = _bank?.title ?? '';
    final urgent = session.timeLimitMs > 0 && _remainingMs(session) <= 60000;
    return _withPopGuard(
      Scaffold(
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
                      title: '模拟考',
                      subtitle:
                          '$bankTitle · 第 ${_index + 1} / ${_questions.length} 题 · 已答 $_answeredCount',
                      showBack: true,
                      actions: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: t.colors.surface2,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: urgent ? t.colors.danger : t.colors.border,
                            ),
                          ),
                          child: Text(
                            _clockText(),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: urgent ? t.colors.danger : t.colors.text,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '答题卡',
                          onPressed: _showAnswerCard,
                          icon: const Icon(Icons.grid_view_rounded),
                        ),
                      ],
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        children: [
                          _questionCard(t, q),
                          const SizedBox(height: 12),
                          if (q.type.isChoice) _choiceBody(t, q),
                          if (q.type == PracticeQuestionType.fill)
                            _fillBody(t, q),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _index > 0 && !_submitting
                                  ? _previous
                                  : null,
                              child: const Text('上一题'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed:
                                  _submitting || _index >= _questions.length - 1
                                  ? null
                                  : _next,
                              child: const Text('下一题'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _submitting
                                  ? null
                                  : () => _submitExam(),
                              child: const Text('交卷'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _questionCard(PaperTheme t, PracticeQuestion q) {
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                q.chapter,
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              Text(
                q.typeLabel,
                style: TextStyle(
                  fontSize: 12,
                  color: t.colors.accentStrong,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(q.stem, style: const TextStyle(fontSize: 16, height: 1.65)),
          if (q.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            _ExamImages(images: q.images),
          ],
        ],
      ),
    );
  }

  Widget _choiceBody(PaperTheme t, PracticeQuestion q) {
    final options = q.type == PracticeQuestionType.judge
        ? const ['正确', '错误']
        : q.options;
    final multiple = q.type == PracticeQuestionType.multiple;
    final order = _optionOrder(q);
    final selected = (_answers[q.id]?.selectedOptions ?? const []).toSet();
    return Column(
      children: [
        for (var display = 0; display < order.length; display++) ...[
          Builder(
            builder: (context) {
              final original = originalOptionAt(order, display);
              return _ExamOptionTile(
                label: q.type == PracticeQuestionType.judge
                    ? (original == 0 ? '对' : '错')
                    : practiceOptionLetter(display),
                text: options[original],
                selected: selected.contains(original),
                multiple: multiple,
                onTap: _submitting ? null : () => _toggleOption(q, original),
              );
            },
          ),
          if (display != order.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _fillBody(PaperTheme t, PracticeQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _fillControllers.length; i++) ...[
          NativeTextField(
            controller: _fillControllers[i],
            enabled: !_submitting,
            onChanged: (_) {
              _syncFillAnswer();
              _schedulePersist();
            },
            decoration: InputDecoration(
              labelText: _fillControllers.length == 1 ? '你的答案' : '第 ${i + 1} 空',
              border: const OutlineInputBorder(),
            ),
          ),
          if (i != _fillControllers.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildResult(
    BuildContext context,
    PaperTheme t,
    PracticeExamRecord record,
  ) {
    final chapterStats = <String, ({int correct, int total})>{};
    for (final result in record.results) {
      final old = chapterStats[result.chapter] ?? (correct: 0, total: 0);
      chapterStats[result.chapter] = (
        correct: old.correct + (result.correct ? 1 : 0),
        total: old.total + 1,
      );
    }
    final wrongResults = record.results
        .where((result) => !result.correct)
        .toList(growable: false);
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
                  const PageHeader(title: '模拟考成绩', showBack: true),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      children: [
                        PaperCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                record.bankTitle,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                record.chapter == null
                                    ? '全部章节 · 共 ${record.total} 题'
                                    : '${record.chapter} · 共 ${record.total} 题',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.colors.hint,
                                ),
                              ),
                              if (record.autoSubmitted) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '时间到，已自动交卷。',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: t.colors.warning,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: StatBlock(
                                      value:
                                          '${(record.scoreRate * 100).toStringAsFixed(0)}%',
                                      label: '得分率',
                                      color: t.colors.accentStrong,
                                    ),
                                  ),
                                  Expanded(
                                    child: StatBlock(
                                      value:
                                          '${record.correct}/${record.total}',
                                      label: '答对',
                                      color: t.colors.success,
                                    ),
                                  ),
                                  Expanded(
                                    child: StatBlock(
                                      value: '${record.wrong}',
                                      label: '答错',
                                      color: t.colors.danger,
                                    ),
                                  ),
                                  Expanded(
                                    child: StatBlock(
                                      value: '${record.unanswered}',
                                      label: '未作答',
                                      color: t.colors.warning,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '用时 ${_formatDuration(record.durationMs)}'
                                '${record.timeLimitMs > 0 ? ' · 限时 ${_formatDuration(record.timeLimitMs)}' : ' · 不限时'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.colors.hint,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (chapterStats.isNotEmpty) ...[
                          Text(
                            '章节表现',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: t.colors.text2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          PaperCard(
                            child: Column(
                              children: [
                                for (final entry in chapterStats.entries)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            entry.key,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${entry.value.correct}/${entry.value.total}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: t.colors.text2,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 72,
                                          child: LinearProgressIndicator(
                                            value: entry.value.total > 0
                                                ? entry.value.correct /
                                                      entry.value.total
                                                : 0,
                                            minHeight: 6,
                                            borderRadius: BorderRadius.circular(
                                              3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        Text(
                          wrongResults.isEmpty
                              ? '全部答对，没有错题。'
                              : '错题回顾（${wrongResults.length}）',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: t.colors.text2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (wrongResults.isNotEmpty) ...[
                          for (final result in wrongResults) ...[
                            _buildWrongReview(context, t, result),
                            const SizedBox(height: 8),
                          ],
                          OutlinedButton.icon(
                            key: const ValueKey('practice-exam-redo-wrong'),
                            onPressed: () {
                              final ids = wrongResults
                                  .map((result) => result.questionId)
                                  .join(',');
                              final query = Uri(queryParameters: {'ids': ids})
                                  .query;
                              context.push(
                                '/practice/session/${record.bankId}?$query',
                              );
                            },
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: Text('重练本次错题（${wrongResults.length}）'),
                          ),
                        ],
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => context.pop(),
                          child: const Text('返回题库'),
                        ),
                      ],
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

  Widget _buildWrongReview(
    BuildContext context,
    PaperTheme t,
    PracticeExamQuestionResult result,
  ) {
    final bank = _bank;
    final question = bank?.questionById(result.questionId);
    final index = _questions.indexWhere((q) => q.id == result.questionId);
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                index >= 0 ? '第 ${index + 1} 题' : '题目已删除',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: t.colors.danger,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.chapter,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: t.colors.hint),
                ),
              ),
            ],
          ),
          if (question != null) ...[
            const SizedBox(height: 6),
            Text(
              question.stem,
              style: const TextStyle(fontSize: 14, height: 1.55),
            ),
            const SizedBox(height: 6),
            Text(
              result.answered ? '你的答案：${result.userAnswer}' : '未作答',
              style: TextStyle(fontSize: 12, color: t.colors.text2),
            ),
            Text(
              '正确答案：${question.correctAnswerDisplay}',
              style: TextStyle(fontSize: 12, color: t.colors.success),
            ),
            if (question.explanation.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '解析：${question.explanation}',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: t.colors.text2,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _formatDuration(int milliseconds) {
    final totalSeconds = (milliseconds / 1000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    if (minutes >= 60) {
      final hours = minutes ~/ 60;
      final rest = minutes % 60;
      return '$hours 小时 $rest 分';
    }
    return '$minutes 分 ${seconds.toString().padLeft(2, '0')} 秒';
  }
}

class _ExamOptionTile extends StatelessWidget {
  const _ExamOptionTile({
    required this.label,
    required this.text,
    required this.selected,
    required this.multiple,
    required this.onTap,
  });

  final String label;
  final String text;
  final bool selected;
  final bool multiple;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final border = selected ? t.colors.accent : t.colors.border;
    final background = selected ? t.colors.accentSoft : t.colors.surface2;
    final marker = selected
        ? (multiple ? Icons.check_box : Icons.radio_button_checked)
        : (multiple
              ? Icons.check_box_outline_blank
              : Icons.radio_button_unchecked);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radii.md),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.colors.text2,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                marker,
                size: 20,
                color: selected ? t.colors.accent : t.colors.text3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExamImages extends StatelessWidget {
  const _ExamImages({required this.images});
  final List<String> images;

  @override
  Widget build(BuildContext context) {
    final widgets = <Widget>[];
    for (final raw in images) {
      try {
        final payload = raw.contains(',')
            ? raw.substring(raw.indexOf(',') + 1)
            : raw;
        final bytes = base64Decode(payload);
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                Uint8List.fromList(bytes),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          ),
        );
      } catch (_) {
        // 坏图片不影响作答。
      }
    }
    if (widgets.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}
