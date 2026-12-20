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
import '../ai/ai_client.dart';
import '../ai/ai_secret_store.dart';
import 'practice_ai_grader.dart';
import 'practice_grade.dart';
import 'practice_models.dart';
import 'practice_weakness.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

class PracticeSessionPage extends ConsumerStatefulWidget {
  const PracticeSessionPage({
    super.key,
    required this.bankId,
    this.chapter,
    this.wrongOnly = false,
    this.questionId,
    this.questionIds = const [],
    this.resume = false,
    this.shuffleOrder = false,
    this.unansweredOnly = false,
    this.weakness,
  });

  final String bankId;
  final String? chapter;
  final bool wrongOnly;
  final String? questionId;

  /// 指定题目顺序（模拟考错题重练）；为空时按常规筛选。
  final List<String> questionIds;
  final bool resume;
  final bool shuffleOrder;
  final bool unansweredOnly;
  final PracticeWeaknessType? weakness;

  @override
  ConsumerState<PracticeSessionPage> createState() =>
      _PracticeSessionPageState();
}

class _PracticeSessionPageState extends ConsumerState<PracticeSessionPage> {
  bool _loading = true;
  String? _error;
  PracticeBank? _bank;
  List<PracticeQuestion> _questions = const [];
  int _index = 0;
  bool _finished = false;

  bool _busy = false;
  bool _submitted = false;
  bool _correct = false;
  String? _userAnswer;
  PracticeSubjectiveGrade? _grade;
  String? _aiError;
  Set<int> _selected = <int>{};
  List<TextEditingController> _fillControllers = <TextEditingController>[];
  final _subjectiveController = TextEditingController();

  int _objectiveCorrect = 0;
  int _objectiveWrong = 0;
  int _subjectiveAttempts = 0;
  double _subjectiveScoreSum = 0;
  double _subjectiveMaxSum = 0;
  String? _gradeModel;
  int? _gradeElapsedMs;
  Set<String> _answeredIds = <String>{};
  String _aiReasoningEffort = '';
  bool _allowExit = false;

  /// 本轮选项显示顺序的种子（0 = 尚未生成/旧断点）与当前全局开关。
  int _optionSeed = 0;
  bool _shuffleOptions = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _fillControllers) {
      controller.dispose();
    }
    _subjectiveController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await ref.read(practiceRepositoryProvider).load();
      var shuffleOptions = true;
      try {
        shuffleOptions = await ref.read(optionShuffleProvider.future);
      } catch (_) {
        // 设置读不到时采用默认开，不阻断刷题。
      }
      _shuffleOptions = shuffleOptions;
      final bank = data.bankById(widget.bankId);
      if (bank == null) {
        throw StateError('题库不存在，可能已被删除');
      }
      PracticeActiveSession? active;
      if (widget.resume) {
        final saved = data.activeSession;
        if (saved != null && saved.bankId == bank.id) active = saved;
      }
      List<PracticeQuestion> questions = const [];
      if (active != null) {
        _optionSeed = active.optionSeed > 0
            ? active.optionSeed
            : _newOptionSeed();
        final byId = {for (final q in bank.questions) q.id: q};
        questions = [
          for (final id in active.questionIds)
            if (byId[id] != null) byId[id]!,
        ];
        if (questions.isEmpty) active = null;
      }
      if (active == null) {
        questions = bank.questions.toList(growable: false);
        if (widget.questionIds.isNotEmpty) {
          final byId = {for (final q in bank.questions) q.id: q};
          questions = [
            for (final id in widget.questionIds)
              if (byId[id] != null) byId[id]!,
          ];
        } else if (widget.questionId != null) {
          questions = questions
              .where((q) => q.id == widget.questionId)
              .toList(growable: false);
        } else {
          if (widget.chapter != null) {
            questions = questions
                .where((q) => q.chapter == widget.chapter)
                .toList(growable: false);
          }
          if (widget.wrongOnly) {
            questions = questions
                .where((q) {
                  final stats = data.statsFor(bank.id, q.id);
                  return q.isObjective &&
                      stats.wrong > 0 &&
                      !stats.wrongCleared;
                })
                .toList(growable: false);
          }
          if (widget.weakness != null) {
            questions = questions
                .where(
                  (q) => matchesPracticeWeakness(
                    q,
                    data,
                    bank.id,
                    widget.weakness!,
                  ),
                )
                .toList(growable: false);
          }
          if (widget.unansweredOnly) {
            questions = questions
                .where((q) {
                  final stats = data.statsFor(bank.id, q.id);
                  return q.isObjective
                      ? stats.attempts == 0
                      : stats.subjectiveAttempts == 0;
                })
                .toList(growable: false);
          }
          if (widget.shuffleOrder && questions.length > 1) {
            final shuffled = List<PracticeQuestion>.of(questions)
              ..shuffle(Random());
            questions = List.unmodifiable(shuffled);
          }
        }
      }
      if (questions.isEmpty) {
        throw StateError('当前筛选下没有可练习的题目');
      }
      _bank = bank;
      _questions = questions;
      _aiReasoningEffort = data.aiReasoningEffort;
      if (active != null) {
        _answeredIds = active.answeredIds.toSet();
        _objectiveCorrect = active.objectiveCorrect;
        _objectiveWrong = active.objectiveWrong;
        _subjectiveAttempts = active.subjectiveAttempts;
        _subjectiveScoreSum = active.subjectiveScoreSum;
        _subjectiveMaxSum = active.subjectiveMaxSum;
        var idx = active.index;
        if (idx < 0) idx = 0;
        while (idx < questions.length &&
            _answeredIds.contains(questions[idx].id)) {
          idx++;
        }
        if (idx >= questions.length) {
          _finished = true;
          _index = questions.length - 1;
        } else {
          _index = idx;
          _prepareQuestion();
        }
      } else {
        _optionSeed = _newOptionSeed();
        _index = 0;
        _answeredIds = <String>{};
        _objectiveCorrect = 0;
        _objectiveWrong = 0;
        _subjectiveAttempts = 0;
        _subjectiveScoreSum = 0;
        _subjectiveMaxSum = 0;
        _finished = false;
        _prepareQuestion();
      }
      if (!mounted) return;
      setState(() => _loading = false);
      if (_finished) {
        await ref.read(practiceRepositoryProvider).clearActiveSession();
      } else {
        await _persistSession();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  int _newOptionSeed() {
    // 0 保留给「旧断点未记录种子」，不要把 0 当有效种子。
    final value = Random().nextInt(0x7FFFFFFF);
    return value == 0 ? 1 : value;
  }

  void _prepareQuestion() {
    for (final controller in _fillControllers) {
      controller.dispose();
    }
    _fillControllers = <TextEditingController>[];
    _subjectiveController.clear();
    _selected = <int>{};
    _submitted = false;
    _correct = false;
    _userAnswer = null;
    _grade = null;
    _aiError = null;
    _gradeModel = null;
    _gradeElapsedMs = null;
    _busy = false;
    if (_questions.isEmpty) return;
    final q = _questions[_index];
    if (q.type == PracticeQuestionType.fill) {
      _fillControllers = [
        for (var i = 0; i < q.blanks.length; i++) TextEditingController(),
      ];
    }
  }

  Future<void> _persistSession() async {
    if (_questions.isEmpty || _finished) return;
    final session = PracticeActiveSession(
      bankId: widget.bankId,
      questionIds: [for (final q in _questions) q.id],
      index: _index,
      chapter: widget.chapter,
      wrongOnly: widget.wrongOnly,
      questionId: widget.questionId,
      answeredIds: _answeredIds.toList(),
      objectiveCorrect: _objectiveCorrect,
      objectiveWrong: _objectiveWrong,
      subjectiveAttempts: _subjectiveAttempts,
      subjectiveScoreSum: _subjectiveScoreSum,
      subjectiveMaxSum: _subjectiveMaxSum,
      optionSeed: _optionSeed,
    );
    try {
      await ref.read(practiceRepositoryProvider).saveActiveSession(session);
    } catch (_) {
      // 断点保存失败不应打断当前作答；本轮统计仍会在提交时写入。
    }
  }

  Future<void> _showAnswerCard() async {
    if (_questions.isEmpty) return;
    await showModalBottomSheet<void>(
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
                    '已答 ${_answeredIds.length} / ${_questions.length}',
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
  }

  Widget _answerCardChip(BuildContext sheetContext, int index) {
    final t = PaperTheme.of(context);
    final q = _questions[index];
    final answered = _answeredIds.contains(q.id);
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
      onTap: () {
        if (current) return;
        if (answered) {
          _toast('本轮已作答');
          return;
        }
        Navigator.of(sheetContext).pop();
        setState(() {
          _index = index;
          _prepareQuestion();
        });
        _persistSession();
      },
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

  Widget _withPopGuard(Widget child) {
    return PopScope(
      canPop: _finished || _allowExit,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('退出本轮练习？'),
            content: const Text('当前进度已自动保存，可以在题库页继续上次练习。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('继续练习'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('退出并保存'),
              ),
            ],
          ),
        );
        if (ok == true && mounted) {
          setState(() => _allowExit = true);
          Navigator.of(context).pop();
        }
      },
      child: child,
    );
  }

  List<String> _fillInputsText() =>
      _fillControllers.map((controller) => controller.text).toList();

  bool _canSubmitObjective(PracticeQuestion q) {
    switch (q.type) {
      case PracticeQuestionType.single:
      case PracticeQuestionType.judge:
        return _selected.length == 1;
      case PracticeQuestionType.multiple:
        return _selected.isNotEmpty;
      case PracticeQuestionType.fill:
        return _fillControllers.isNotEmpty &&
            _fillControllers.every((c) => c.text.trim().isNotEmpty);
      case PracticeQuestionType.subjective:
        return false;
    }
  }

  Future<void> _submitObjective() async {
    if (_busy || _submitted) return;
    final q = _questions[_index];
    if (!_canSubmitObjective(q)) return;
    final correct = gradePracticeObjective(
      q,
      selectedOptions: _selected,
      fillInputs: _fillInputsText(),
    );
    final answer = practiceAnswerDisplay(
      q,
      selectedOptions: _selected,
      fillInputs: _fillInputsText(),
    );
    setState(() => _busy = true);
    try {
      await ref
          .read(practiceRepositoryProvider)
          .recordObjectiveAttempt(
            bankId: widget.bankId,
            questionId: q.id,
            correct: correct,
            userAnswer: answer,
          );
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _correct = correct;
        _userAnswer = answer;
        _answeredIds.add(q.id);
        if (correct) {
          _objectiveCorrect++;
        } else {
          _objectiveWrong++;
        }
        _busy = false;
      });
      await _persistSession();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('记录作答失败：$e');
    }
  }

  Future<void> _gradeSubjective() async {
    if (_busy || _submitted) return;
    final q = _questions[_index];
    final answer = _subjectiveController.text.trim();
    if (answer.isEmpty) return;
    setState(() {
      _busy = true;
      _aiError = null;
    });
    try {
      final secretStore = ref.read(aiSecretStoreProvider);
      final hasKey = await secretStore.hasApiKey();
      final config = await ref
          .read(aiCloudConfigStoreProvider)
          .load(hasApiKey: hasKey);
      if (!config.isReady) {
        throw const PracticeGradeException(
          '未配置云端 AI：请先到 设置 → AI 开启云端 AI 并填写 API Key',
        );
      }
      final apiKey = await secretStore.readApiKey();
      if (apiKey == null || apiKey.trim().isEmpty) {
        throw const PracticeGradeException('未找到云端 AI 的 API Key');
      }
      final client = OpenAiCompatibleClient(
        baseUrl: config.effectiveBaseUrl,
        timeout: const Duration(seconds: 120),
      );
      final stopwatch = Stopwatch()..start();
      final grade = await const PracticeAiGrader().grade(
        question: q,
        answer: answer,
        client: client,
        apiKey: apiKey,
        model: config.effectiveModel,
        reasoningEffort: _aiReasoningEffort,
      );
      stopwatch.stop();
      await ref
          .read(practiceRepositoryProvider)
          .recordSubjectiveAttempt(
            bankId: widget.bankId,
            questionId: q.id,
            score: grade.score,
            maxScore: grade.maxScore,
            feedback: grade.feedback,
          );
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _grade = grade;
        _userAnswer = answer;
        _answeredIds.add(q.id);
        _subjectiveAttempts++;
        _subjectiveScoreSum += grade.score;
        _subjectiveMaxSum += grade.maxScore;
        _gradeModel = config.effectiveModel;
        _gradeElapsedMs = stopwatch.elapsedMilliseconds;
        _busy = false;
      });
      await _persistSession();
    } catch (e) {
      if (!mounted) return;
      final message = switch (e) {
        AiClientError() => e.message,
        PracticeGradeException() => e.message,
        AiSecretError() => e.message,
        _ => 'AI 判分失败：$e',
      };
      setState(() {
        _busy = false;
        _aiError = message;
      });
    }
  }

  Future<void> _manualScore() async {
    if (_busy || _submitted) return;
    final q = _questions[_index];
    final maxScore = q.maxScore > 0 ? q.maxScore : 10.0;
    final score = await showDialog<double>(
      context: context,
      builder: (context) => _ManualScoreDialog(maxScore: maxScore),
    );
    if (score == null || !mounted) return;
    final answer = _subjectiveController.text.trim();
    setState(() => _busy = true);
    try {
      await ref
          .read(practiceRepositoryProvider)
          .recordSubjectiveAttempt(
            bankId: widget.bankId,
            questionId: q.id,
            score: score,
            maxScore: maxScore,
            feedback: '手动评分',
          );
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _grade = PracticeSubjectiveGrade(
          score: score,
          maxScore: maxScore,
          feedback: '手动评分',
        );
        _userAnswer = answer;
        _answeredIds.add(q.id);
        _subjectiveAttempts++;
        _subjectiveScoreSum += score;
        _subjectiveMaxSum += maxScore;
        _busy = false;
      });
      await _persistSession();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('记录评分失败：$e');
    }
  }

  Future<void> _next() async {
    if (_index >= _questions.length - 1) {
      setState(() => _finished = true);
      await ref.read(practiceRepositoryProvider).clearActiveSession();
      return;
    }
    setState(() {
      _index++;
      _prepareQuestion();
    });
    await _persistSession();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
    if (_error != null) {
      return Scaffold(
        backgroundColor: t.colors.bg,
        body: Stack(
          children: [
            const Positioned.fill(child: PaperNoise()),
            SafeArea(
              child: ContentWidth(
                child: Column(
                  children: [
                    const PageHeader(title: '刷题', showBack: true),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: PaperCard(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!),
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
    if (_finished) return _buildFinished(context, t);
    final q = _questions[_index];
    final bankTitle = _bank?.title ?? '';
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
                      title: '刷题',
                      subtitle:
                          '$bankTitle · 第 ${_index + 1} / ${_questions.length} 题',
                      showBack: true,
                      actions: [
                        IconButton(
                          tooltip: '答题卡',
                          onPressed: _showAnswerCard,
                          icon: const Icon(Icons.grid_view_rounded),
                        ),
                      ],
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                        children: [
                          _questionCard(context, t, q),
                          const SizedBox(height: 12),
                          if (q.type.isChoice) _choiceBody(t, q),
                          if (q.type == PracticeQuestionType.fill)
                            _fillBody(t, q),
                          if (q.type == PracticeQuestionType.subjective)
                            _subjectiveBody(t, q),
                          const SizedBox(height: 12),
                          // 提交答案与下一题共用同一个按钮槽：结果卡必须放在它下方，
                          // 避免提交后按钮被答案内容顶下去，手指位置发生跳动。
                          if (!_submitted)
                            FilledButton(
                              onPressed: _busy
                                  ? null
                                  : q.type == PracticeQuestionType.subjective
                                  ? (_subjectiveController.text.trim().isEmpty
                                        ? null
                                        : _gradeSubjective)
                                  : (_canSubmitObjective(q)
                                        ? _submitObjective
                                        : null),
                              child: Text(
                                _busy
                                    ? (q.type == PracticeQuestionType.subjective
                                          ? 'AI 判分中…'
                                          : '记录中…')
                                    : (q.type == PracticeQuestionType.subjective
                                          ? 'AI 判分'
                                          : '提交答案'),
                              ),
                            )
                          else
                            FilledButton(
                              onPressed: _next,
                              child: Text(
                                _index >= _questions.length - 1
                                    ? '查看本次结果'
                                    : '下一题',
                              ),
                            ),
                          if (!_submitted &&
                              q.type == PracticeQuestionType.subjective &&
                              !_busy) ...[
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: _manualScore,
                              child: const Text('手动评分'),
                            ),
                          ],
                          if (_aiError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _aiError!,
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.danger,
                              ),
                            ),
                          ],
                          if (_submitted) ...[
                            const SizedBox(height: 12),
                            _resultCard(t, q),
                          ],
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

  Widget _questionCard(BuildContext context, PaperTheme t, PracticeQuestion q) {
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
              Text(
                '满分 ${q.maxScore.toStringAsFixed(0)}',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(q.stem, style: const TextStyle(fontSize: 16, height: 1.65)),
          if (q.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PracticeImages(images: q.images),
          ],
        ],
      ),
    );
  }

  List<int> _optionOrder(PracticeQuestion q, List<String> options) =>
      optionDisplayOrder(
        options: options,
        seed: '$_optionSeed:${q.id}',
        enabled: _shuffleOptions && q.type != PracticeQuestionType.judge,
      );

  /// 当前题目若为单选/多选，按**本次显示位置**生成字母答案。
  ///
  /// 仅用于当前作答反馈；写入统计/错题本/CSV/打印仍用原始顺序字母。
  String _choiceDisplayAnswer(
    PracticeQuestion q, {
    required Set<int> originalSelected,
  }) {
    final order = _optionOrder(q, q.options);
    final letters = <String>[];
    for (var display = 0; display < order.length; display++) {
      if (originalSelected.contains(order[display])) {
        letters.add(practiceOptionLetter(display));
      }
    }
    return letters.join('、');
  }

  String _userAnswerDisplay(PracticeQuestion q) {
    if (q.type == PracticeQuestionType.single ||
        q.type == PracticeQuestionType.multiple) {
      return _choiceDisplayAnswer(q, originalSelected: _selected);
    }
    return _userAnswer ?? '';
  }

  String _correctAnswerDisplay(PracticeQuestion q) {
    if (q.type == PracticeQuestionType.single ||
        q.type == PracticeQuestionType.multiple) {
      return _choiceDisplayAnswer(
        q,
        originalSelected: q.correctOptions.toSet(),
      );
    }
    return q.correctAnswerDisplay;
  }

  Widget _choiceBody(PaperTheme t, PracticeQuestion q) {
    final options = q.type == PracticeQuestionType.judge
        ? const ['正确', '错误']
        : q.options;
    final multiple = q.type == PracticeQuestionType.multiple;
    // 显示顺序 → 原始下标。选中集合/判分/历史答案仍全部是原始下标。
    final order = _optionOrder(q, options);
    return Column(
      children: [
        for (var display = 0; display < order.length; display++) ...[
          Builder(
            builder: (context) {
              final original = originalOptionAt(order, display);
              final selected = _selected.contains(original);
              final correctOption = q.type == PracticeQuestionType.judge
                  ? (original == 0) == (q.judgeAnswer == true)
                  : q.correctOptions.contains(original);
              return _OptionTile(
                // 字母跟着显示位置走（随机后考生看到的是打乱后的 A/B/C），
                // 但存储的作答仍是原始顺序字母。
                label: q.type == PracticeQuestionType.judge
                    ? (original == 0 ? '对' : '错')
                    : practiceOptionLetter(display),
                text: options[original],
                selected: selected,
                multiple: multiple,
                correct: _submitted ? correctOption : null,
                onTap: _submitted || _busy
                    ? null
                    : () {
                        setState(() {
                          if (multiple) {
                            if (_selected.contains(original)) {
                              _selected.remove(original);
                            } else {
                              _selected.add(original);
                            }
                          } else {
                            _selected = <int>{original};
                          }
                        });
                      },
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
            enabled: !_submitted && !_busy,
            onChanged: (_) => setState(() {}),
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

  Widget _subjectiveBody(PaperTheme t, PracticeQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NativeTextField(
          controller: _subjectiveController,
          enabled: !_submitted && !_busy,
          minLines: 3,
          maxLines: 8,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: '输入你的答案……',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '主观题由 AI 评分并显示得分率，不计入错题统计；需在 设置 → AI 配置云端 AI。',
          style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.hint),
        ),
      ],
    );
  }

  Widget _resultCard(PaperTheme t, PracticeQuestion q) {
    if (q.isObjective) {
      final color = _correct ? t.colors.success : t.colors.danger;
      return PaperCard(
        color: color.withValues(alpha: 0.08),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _correct ? '回答正确' : '回答错误',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '你的答案：${_userAnswerDisplay(q)}',
              style: TextStyle(fontSize: 13, color: t.colors.text2),
            ),
            const SizedBox(height: 4),
            Text(
              '正确答案：${_correctAnswerDisplay(q)}',
              style: TextStyle(fontSize: 13, color: t.colors.success),
            ),
            if (q.explanation.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '解析：${q.explanation}',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: t.colors.text2,
                ),
              ),
            ],
          ],
        ),
      );
    }
    final grade = _grade;
    if (grade == null) return const SizedBox.shrink();
    return PaperCard(
      color: t.colors.accentSoft,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '评分结果',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: t.colors.accentStrong,
                ),
              ),
              const Spacer(),
              Text(
                '${grade.score.toStringAsFixed(1)} / ${grade.maxScore.toStringAsFixed(1)}（${grade.percentText}）',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.colors.text,
                ),
              ),
            ],
          ),
          if (grade.feedback.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              grade.feedback,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: t.colors.text2,
              ),
            ),
          ],
          if (_gradeModel != null) ...[
            const SizedBox(height: 6),
            Text(
              '模型：$_gradeModel${_gradeElapsedMs != null ? ' · 用时 $_gradeElapsedMs ms' : ''}',
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '参考答案：${q.referenceAnswer.isEmpty ? '（未提供）' : q.referenceAnswer}',
            style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text2),
          ),
          if (q.scoringPoints.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '评分要点：${q.scoringPoints.join('；')}',
              style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.hint),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            '主观题不计入错题统计。',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
        ],
      ),
    );
  }

  Widget _buildFinished(BuildContext context, PaperTheme t) {
    final subjectiveRate = _subjectiveMaxSum > 0
        ? _subjectiveScoreSum / _subjectiveMaxSum
        : 0.0;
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
                  const PageHeader(title: '本次练习结果', showBack: true),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      children: [
                        PaperCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '共 ${_questions.length} 题',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: StatBlock(
                                      value: '$_objectiveCorrect',
                                      label: '客观题答对',
                                      color: t.colors.success,
                                    ),
                                  ),
                                  Expanded(
                                    child: StatBlock(
                                      value: '$_objectiveWrong',
                                      label: '客观题答错',
                                      color: t.colors.danger,
                                    ),
                                  ),
                                  Expanded(
                                    child: StatBlock(
                                      value: _subjectiveAttempts > 0
                                          ? '${(subjectiveRate * 100).toStringAsFixed(0)}%'
                                          : '—',
                                      label: '主观得分率',
                                      color: t.colors.warning,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '答错的客观题已记录；主观题只记录得分率，不计入错题。',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.colors.hint,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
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
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.label,
    required this.text,
    required this.selected,
    required this.multiple,
    required this.correct,
    required this.onTap,
  });

  final String label;
  final String text;
  final bool selected;
  final bool multiple;
  final bool? correct;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final Color border;
    final Color background;
    if (correct == true) {
      border = t.colors.success;
      background = t.colors.success.withValues(alpha: 0.12);
    } else if (correct == false && selected) {
      border = t.colors.danger;
      background = t.colors.danger.withValues(alpha: 0.10);
    } else if (selected) {
      border = t.colors.accent;
      background = t.colors.accentSoft;
    } else {
      border = t.colors.border;
      background = t.colors.surface2;
    }
    final icon = correct == true
        ? Icons.check_circle
        : (correct == false && selected ? Icons.cancel : null);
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
              if (icon != null)
                Icon(icon, size: 20, color: border)
              else
                Icon(marker, size: 20, color: t.colors.text3),
            ],
          ),
        ),
      ),
    );
  }
}

class _PracticeImages extends StatelessWidget {
  const _PracticeImages({required this.images});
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
      } catch (_) {}
    }
    if (widgets.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

class _ManualScoreDialog extends StatefulWidget {
  const _ManualScoreDialog({required this.maxScore});
  final double maxScore;

  @override
  State<_ManualScoreDialog> createState() => _ManualScoreDialogState();
}

class _ManualScoreDialogState extends State<_ManualScoreDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final value = double.tryParse(_controller.text.trim());
    if (value == null || value < 0 || value > widget.maxScore) {
      setState(() {
        _error = '请输入 0 到 ${widget.maxScore.toStringAsFixed(1)} 之间的分数';
      });
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('手动评分'),
      content: NativeTextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: '得分（0 - ${widget.maxScore.toStringAsFixed(1)}）',
          errorText: _error,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('确认')),
      ],
    );
  }
}
