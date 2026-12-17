import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../ai/ai_client.dart';
import '../ai/ai_secret_store.dart';
import 'practice_ai_grader.dart';
import 'practice_grade.dart';
import 'practice_models.dart';

class PracticeSessionPage extends ConsumerStatefulWidget {
  const PracticeSessionPage({
    super.key,
    required this.bankId,
    this.chapter,
    this.wrongOnly = false,
  });

  final String bankId;
  final String? chapter;
  final bool wrongOnly;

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
      final bank = data.bankById(widget.bankId);
      if (bank == null) {
        throw StateError('题库不存在，可能已被删除');
      }
      var questions = widget.chapter == null
          ? bank.questions
          : bank.questions
                .where((q) => q.chapter == widget.chapter)
                .toList(growable: false);
      if (widget.wrongOnly) {
        questions = questions
            .where((q) => q.isObjective && data.statsFor(bank.id, q.id).wrong > 0)
            .toList(growable: false);
      }
      if (questions.isEmpty) {
        throw StateError('当前筛选下没有可练习的题目');
      }
      _bank = bank;
      _questions = questions;
      _index = 0;
      _prepareQuestion();
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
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
    _busy = false;
    if (_questions.isEmpty) return;
    final q = _questions[_index];
    if (q.type == PracticeQuestionType.fill) {
      _fillControllers = [
        for (var i = 0; i < q.blanks.length; i++) TextEditingController(),
      ];
    }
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
        if (correct) {
          _objectiveCorrect++;
        } else {
          _objectiveWrong++;
        }
        _busy = false;
      });
      ref.invalidate(practiceDataProvider);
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
      final client = OpenAiCompatibleClient(baseUrl: config.effectiveBaseUrl);
      final grade = await const PracticeAiGrader().grade(
        question: q,
        answer: answer,
        client: client,
        apiKey: apiKey,
        model: config.effectiveModel,
      );
      await ref
          .read(practiceRepositoryProvider)
          .recordSubjectiveAttempt(
            bankId: widget.bankId,
            questionId: q.id,
            score: grade.score,
            maxScore: grade.maxScore,
          );
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _grade = grade;
        _userAnswer = answer;
        _subjectiveAttempts++;
        _subjectiveScoreSum += grade.score;
        _subjectiveMaxSum += grade.maxScore;
        _busy = false;
      });
      ref.invalidate(practiceDataProvider);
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
        _subjectiveAttempts++;
        _subjectiveScoreSum += score;
        _subjectiveMaxSum += maxScore;
        _busy = false;
      });
      ref.invalidate(practiceDataProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('记录评分失败：$e');
    }
  }

  void _next() {
    if (_index >= _questions.length - 1) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _prepareQuestion();
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
                    subtitle:
                        '$bankTitle · 第 ${_index + 1} / ${_questions.length} 题',
                    showBack: true,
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
                        if (_submitted) _resultCard(t, q),
                        const SizedBox(height: 12),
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
                            style: TextStyle(fontSize: 12, color: t.colors.danger),
                          ),
                        ],
                        if (_submitted) ...[
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _next,
                            child: Text(
                              _index >= _questions.length - 1
                                  ? '查看本次结果'
                                  : '下一题',
                            ),
                          ),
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
    );
  }

  Widget _questionCard(
    BuildContext context,
    PaperTheme t,
    PracticeQuestion q,
  ) {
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
          Text(
            q.stem,
            style: const TextStyle(fontSize: 16, height: 1.65),
          ),
          if (q.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PracticeImages(images: q.images),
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
    return Column(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          Builder(
            builder: (context) {
              final selected = _selected.contains(i);
              final correctOption = q.type == PracticeQuestionType.judge
                  ? (i == 0) == (q.judgeAnswer == true)
                  : q.correctOptions.contains(i);
              return _OptionTile(
                label: q.type == PracticeQuestionType.judge
                    ? (i == 0 ? '对' : '错')
                    : practiceOptionLetter(i),
                text: options[i],
                selected: selected,
                multiple: multiple,
                correct: _submitted ? correctOption : null,
                onTap: _submitted || _busy
                    ? null
                    : () {
                        setState(() {
                          if (multiple) {
                            if (_selected.contains(i)) {
                              _selected.remove(i);
                            } else {
                              _selected.add(i);
                            }
                          } else {
                            _selected = <int>{i};
                          }
                        });
                      },
              );
            },
          ),
          if (i != options.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _fillBody(PaperTheme t, PracticeQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _fillControllers.length; i++) ...[
          TextField(
            controller: _fillControllers[i],
            enabled: !_submitted && !_busy,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: _fillControllers.length == 1
                  ? '你的答案'
                  : '第 ${i + 1} 空',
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
        TextField(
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
              '你的答案：${_userAnswer ?? ''}',
              style: TextStyle(fontSize: 13, color: t.colors.text2),
            ),
            const SizedBox(height: 4),
            Text(
              '正确答案：${q.correctAnswerDisplay}',
              style: TextStyle(fontSize: 13, color: t.colors.success),
            ),
            if (q.explanation.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '解析：${q.explanation}',
                style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text2),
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
              style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text2),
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
        : (multiple ? Icons.check_box_outline_blank : Icons.radio_button_unchecked);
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
                child: Text(text, style: const TextStyle(fontSize: 14, height: 1.5)),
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
        final payload = raw.contains(',') ? raw.substring(raw.indexOf(',') + 1) : raw;
        final bytes = base64Decode(payload);
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                Uint8List.fromList(bytes),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => const SizedBox.shrink(),
              ),
            ),
          ),
        );
      } catch (_) {}
    }
    if (widgets.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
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
      content: TextField(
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
