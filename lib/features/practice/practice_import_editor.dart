import 'package:material_ui/material_ui.dart';

import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'practice_edit.dart';
import 'practice_import.dart';
import 'practice_models.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// 导入预览：支持逐题编辑、移除与批量修正，确认后返回编辑好的导入结果。
class PracticeImportPreviewDialog extends StatefulWidget {
  const PracticeImportPreviewDialog({super.key, required this.result});

  final PracticeImportResult result;

  @override
  State<PracticeImportPreviewDialog> createState() =>
      _PracticeImportPreviewDialogState();
}

class _PracticeImportPreviewDialogState
    extends State<PracticeImportPreviewDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _sourceController;
  late List<PracticeQuestion> _questions;
  late final List<String> _warnings;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.result.title);
    _sourceController = TextEditingController(text: widget.result.source);
    _questions = [...widget.result.questions];
    _warnings = [...widget.result.warnings];
    _titleController.addListener(_onTitleChanged);
  }

  void _onTitleChanged() => setState(() {});

  @override
  void dispose() {
    _titleController.removeListener(_onTitleChanged);
    _titleController.dispose();
    _sourceController.dispose();
    super.dispose();
  }

  List<String> get _problems {
    final out = <String>[];
    if (_titleController.text.trim().isEmpty) out.add('题库名称不能为空');
    if (_questions.isEmpty) out.add('至少保留 1 道题');
    for (var i = 0; i < _questions.length; i++) {
      final problem = validatePracticeQuestion(_questions[i]);
      if (problem != null) out.add('第 ${i + 1} 题：$problem');
    }
    return out;
  }

  Future<void> _editQuestion(int index) async {
    final edited = await showDialog<PracticeQuestion>(
      context: context,
      builder: (context) => PracticeQuestionEditorDialog(
        initial: _questions[index],
        number: index + 1,
      ),
    );
    if (!mounted || edited == null) return;
    setState(() {
      _questions[index] = edited;
      _notice = '已更新第 ${index + 1} 题';
    });
  }

  void _removeQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    setState(() {
      _questions.removeAt(index);
      _notice = '已移除第 ${index + 1} 题';
    });
  }

  void _trimAll() {
    setState(() {
      _questions = [for (final q in _questions) trimPracticeQuestion(q)];
      _notice = '已去除题干、选项、章节等的首尾空白';
    });
  }

  void _dedupeStems() {
    final before = _questions.length;
    final result = dedupePracticeImportByStem(
      widget.result.copyWith(questions: _questions),
    );
    setState(() {
      _questions = [...result.questions];
      _notice = before == _questions.length
          ? '没有发现题干重复的题目'
          : '已清理 ${before - _questions.length} 道重复题干';
    });
  }

  Future<void> _setChapterAll() async {
    final distinct = _questions.map((q) => q.chapter.trim()).toSet();
    final initial = distinct.length == 1 ? distinct.first : '';
    var value = initial;
    final chapterController = TextEditingController(text: initial);
    final chapter = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('全部设为同一章节'),
        content: NativeTextField(
          controller: chapterController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '章节名称',
            hintText: '留空将归入「未分类」',
          ),
          onChanged: (text) => value = text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(value),
            child: const Text('应用到全部题目'),
          ),
        ],
      ),
    );
    if (!mounted || chapter == null) return;
    final cleaned = chapter.trim().isEmpty ? '未分类' : chapter.trim();
    setState(() {
      _questions = [for (final q in _questions) q.copyWith(chapter: cleaned)];
      _notice = '已将 ${_questions.length} 题章节设为「$cleaned」';
    });
  }

  void _confirm() {
    if (_problems.isNotEmpty) return;
    Navigator.of(context).pop(
      PracticeImportResult(
        title: _titleController.text.trim(),
        source: _sourceController.text.trim(),
        questions: List.unmodifiable(_questions),
        warnings: List.unmodifiable(_warnings),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    final available = size.height - MediaQuery.viewInsetsOf(context).bottom;
    final width = size.width > 660
        ? 560.0
        : (size.width - 96).clamp(240.0, 560.0).toDouble();
    final height = (available - 190).clamp(200.0, 560.0).toDouble();
    final problems = _problems;
    final warnings = widget.result.warnings;
    final chapters = _questions
        .map((q) => q.chapter.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .length;
    return AlertDialog(
      title: const Text('导入预览'),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: SizedBox(
        width: width,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NativeTextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: '题库名称',
                isDense: true,
                errorText: _titleController.text.trim().isEmpty ? '不能为空' : null,
              ),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _sourceController,
              decoration: const InputDecoration(
                labelText: '来源/说明（可选）',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_questions.length} 题 · $chapters 章节',
              style: TextStyle(fontSize: 12, color: t.colors.text2),
            ),
            if (_notice != null) ...[
              const SizedBox(height: 4),
              Text(
                _notice!,
                style: TextStyle(fontSize: 12, color: t.colors.accentStrong),
              ),
            ],
            if (warnings.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Color.lerp(t.colors.surface, t.colors.warning, 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '导入提示 ${warnings.length} 条',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: t.colors.warning,
                      ),
                    ),
                    const SizedBox(height: 2),
                    for (final warning in warnings.take(4))
                      Text(
                        '· $warning',
                        style: TextStyle(fontSize: 11, color: t.colors.text2),
                      ),
                    if (warnings.length > 4)
                      Text(
                        '……另有 ${warnings.length - 4} 条提示',
                        style: TextStyle(fontSize: 11, color: t.colors.hint),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: const Text('去多余空白'),
                  onPressed: _trimAll,
                ),
                ActionChip(
                  avatar: const Icon(Icons.drive_file_move_outline, size: 16),
                  label: const Text('统一章节'),
                  onPressed: _setChapterAll,
                ),
                ActionChip(
                  avatar: const Icon(Icons.content_cut, size: 16),
                  label: const Text('题干去重'),
                  onPressed: _dedupeStems,
                ),
              ],
            ),
            if (problems.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '需修正 ${problems.length} 项：${problems.take(2).join('；')}${problems.length > 2 ? ' …' : ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: t.colors.danger),
              ),
            ],
            const SizedBox(height: 6),
            Expanded(
              child: _questions.isEmpty
                  ? Center(
                      child: Text(
                        '已移除全部题目，无法导入。',
                        style: TextStyle(color: t.colors.text2),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _questions.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final q = _questions[index];
                        final problem = validatePracticeQuestion(q);
                        return PaperCard(
                          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                          onTap: () => _editQuestion(index),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                constraints:
                                    const BoxConstraints(minWidth: 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: problem == null
                                      ? t.colors.surface3
                                      : Color.lerp(
                                          t.colors.surface,
                                          t.colors.danger,
                                          0.15,
                                        ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '#${index + 1}',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: problem == null
                                        ? t.colors.text2
                                        : t.colors.danger,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      q.stem.isEmpty ? '（题干为空）' : q.stem,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${q.typeLabel} · ${q.chapter.trim().isEmpty ? '（章节为空）' : q.chapter}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: t.colors.hint,
                                      ),
                                    ),
                                    if (problem != null)
                                      Text(
                                        problem,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: t.colors.danger,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: '编辑第 ${index + 1} 题',
                                onPressed: () => _editQuestion(index),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                              ),
                              IconButton(
                                tooltip: '移除第 ${index + 1} 题',
                                onPressed: () => _removeQuestion(index),
                                icon: const Icon(Icons.delete_outline, size: 18),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: problems.isEmpty ? _confirm : null,
          child: Text('导入 ${_questions.length} 题'),
        ),
      ],
    );
  }
}

/// 逐题编辑器：覆盖五种题型的题干、章节、选项/答案、解析与主观题评分信息。
class PracticeQuestionEditorDialog extends StatefulWidget {
  const PracticeQuestionEditorDialog({
    super.key,
    required this.initial,
    required this.number,
  });

  final PracticeQuestion initial;
  final int number;

  @override
  State<PracticeQuestionEditorDialog> createState() =>
      _PracticeQuestionEditorDialogState();
}

class _PracticeQuestionEditorDialogState
    extends State<PracticeQuestionEditorDialog> {
  late final TextEditingController _chapterController;
  late final TextEditingController _stemController;
  late final TextEditingController _explanationController;
  late final TextEditingController _referenceController;
  late final TextEditingController _pointsController;
  late final TextEditingController _maxScoreController;
  late PracticeQuestionType _type;
  bool? _judgeAnswer;
  late List<TextEditingController> _optionControllers;
  late Set<int> _correctOptions;
  late List<TextEditingController> _blankControllers;
  String? _error;

  @override
  void initState() {
    super.initState();
    final q = widget.initial;
    _type = q.type;
    _chapterController = TextEditingController(text: q.chapter);
    _stemController = TextEditingController(text: q.stem);
    _explanationController = TextEditingController(text: q.explanation);
    _referenceController = TextEditingController(text: q.referenceAnswer);
    _pointsController = TextEditingController(
      text: q.scoringPoints.join('\n'),
    );
    _maxScoreController = TextEditingController(
      text: _formatScore(q.maxScore),
    );
    _judgeAnswer = q.judgeAnswer;
    _optionControllers = q.type.isChoice
        ? [for (final option in q.options) TextEditingController(text: option)]
        : <TextEditingController>[];
    if (_type.isChoice && _optionControllers.length < 2) {
      while (_optionControllers.length < 2) {
        _optionControllers.add(TextEditingController());
      }
    }
    _correctOptions = {
      for (final index in q.correctOptions)
        if (index >= 0 && index < _optionControllers.length) index,
    };
    if (_type == PracticeQuestionType.single && _correctOptions.length > 1) {
      _correctOptions = {_correctOptions.first};
    }
    _blankControllers = q.type == PracticeQuestionType.fill && q.blanks.isNotEmpty
        ? [
            for (final accepted in q.blanks)
              TextEditingController(text: accepted.join(' | ')),
          ]
        : <TextEditingController>[TextEditingController()];
  }

  static String _formatScore(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }

  @override
  void dispose() {
    _chapterController.dispose();
    _stemController.dispose();
    _explanationController.dispose();
    _referenceController.dispose();
    _pointsController.dispose();
    _maxScoreController.dispose();
    for (final controller in _optionControllers) {
      controller.dispose();
    }
    for (final controller in _blankControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changeType(PracticeQuestionType? type) {
    if (type == null || type == _type) return;
    setState(() {
      _type = type;
      _error = null;
      if (type.isChoice && _optionControllers.length < 2) {
        while (_optionControllers.length < 2) {
          _optionControllers.add(TextEditingController());
        }
      }
      _correctOptions.removeWhere((i) => i >= _optionControllers.length);
      if (type == PracticeQuestionType.single && _correctOptions.length > 1) {
        _correctOptions = {_correctOptions.first};
      }
      if (type == PracticeQuestionType.judge && _judgeAnswer == null) {
        _judgeAnswer = true;
      }
      if (type == PracticeQuestionType.fill && _blankControllers.isEmpty) {
        _blankControllers.add(TextEditingController());
      }
    });
  }

  void _toggleCorrect(int index, bool selected) {
    setState(() {
      if (_type == PracticeQuestionType.single) {
        _correctOptions = selected ? {index} : <int>{};
      } else if (selected) {
        _correctOptions.add(index);
      } else {
        _correctOptions.remove(index);
      }
      _error = null;
    });
  }

  void _addOption() {
    if (_optionControllers.length >= 26) return;
    setState(() {
      _optionControllers.add(TextEditingController());
      _error = null;
    });
  }

  void _removeOption(int index) {
    if (_optionControllers.length <= 2) return;
    setState(() {
      final removed = _optionControllers.removeAt(index);
      removed.dispose();
      _correctOptions = {
        for (final i in _correctOptions)
          if (i < index) i else if (i > index) i - 1,
      };
      _error = null;
    });
  }

  void _addBlank() {
    setState(() {
      _blankControllers.add(TextEditingController());
      _error = null;
    });
  }

  void _removeBlank(int index) {
    if (_blankControllers.length <= 1) return;
    setState(() {
      final removed = _blankControllers.removeAt(index);
      removed.dispose();
      _error = null;
    });
  }

  PracticeQuestion? _collect() {
    final q = widget.initial;
    final chapter = _chapterController.text.trim();
    final stem = _stemController.text.trim();
    final explanation = _explanationController.text.trim();
    PracticeQuestion candidate;
    switch (_type) {
      case PracticeQuestionType.single:
      case PracticeQuestionType.multiple:
        final options = [
          for (final controller in _optionControllers) controller.text.trim(),
        ];
        final correct = _correctOptions.toList()..sort();
        candidate = q.copyWith(
          chapter: chapter,
          type: _type,
          stem: stem,
          explanation: explanation,
          options: options,
          correctOptions: correct,
          judgeAnswer: null,
          blanks: const [],
          referenceAnswer: '',
          scoringPoints: const [],
        );
      case PracticeQuestionType.judge:
        candidate = q.copyWith(
          chapter: chapter,
          type: _type,
          stem: stem,
          explanation: explanation,
          options: const [],
          correctOptions: const [],
          judgeAnswer: _judgeAnswer,
          blanks: const [],
          referenceAnswer: '',
          scoringPoints: const [],
        );
      case PracticeQuestionType.fill:
        final blanks = <List<String>>[];
        for (final controller in _blankControllers) {
          final accepted = controller.text
              .split(RegExp('[|｜]'))
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false);
          blanks.add(accepted);
        }
        candidate = q.copyWith(
          chapter: chapter,
          type: _type,
          stem: stem,
          explanation: explanation,
          options: const [],
          correctOptions: const [],
          judgeAnswer: null,
          blanks: blanks,
          referenceAnswer: '',
          scoringPoints: const [],
        );
      case PracticeQuestionType.subjective:
        final points = _pointsController.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList(growable: false);
        final maxScore = double.tryParse(_maxScoreController.text.trim()) ?? 0;
        candidate = q.copyWith(
          chapter: chapter,
          type: _type,
          stem: stem,
          explanation: explanation,
          options: const [],
          correctOptions: const [],
          judgeAnswer: null,
          blanks: const [],
          referenceAnswer: _referenceController.text.trim(),
          scoringPoints: points,
          maxScore: maxScore,
        );
    }
    final problem = validatePracticeQuestion(candidate);
    if (problem != null) {
      setState(() => _error = problem);
      return null;
    }
    return candidate;
  }

  void _save() {
    final question = _collect();
    if (question == null) return;
    Navigator.of(context).pop(question);
  }

  List<Widget> _choiceFields(PaperTheme t) {
    return [
      Text(
        _type == PracticeQuestionType.single
            ? '选项（勾选唯一正确答案）'
            : '选项（勾选全部正确答案）',
        style: TextStyle(fontSize: 12, color: t.colors.text2),
      ),
      const SizedBox(height: 4),
      for (var i = 0; i < _optionControllers.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  String.fromCharCode(65 + i),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: NativeTextField(
                  controller: _optionControllers[i],
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '选项 ${String.fromCharCode(65 + i)} 内容',
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
              ),
              Checkbox(
                value: _correctOptions.contains(i),
                onChanged: (value) => _toggleCorrect(i, value ?? false),
              ),
              if (_optionControllers.length > 2)
                IconButton(
                  tooltip: '移除选项 ${String.fromCharCode(65 + i)}',
                  onPressed: () => _removeOption(i),
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _optionControllers.length >= 26 ? null : _addOption,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('添加选项'),
        ),
      ),
    ];
  }

  List<Widget> _blankFields(PaperTheme t) {
    return [
      Text(
        '填空答案：每行一个空；同一空的多个可接受答案用 | 分隔',
        style: TextStyle(fontSize: 12, color: t.colors.text2),
      ),
      const SizedBox(height: 4),
      for (var i = 0; i < _blankControllers.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(width: 44, child: Text('空${i + 1}')),
              Expanded(
                child: NativeTextField(
                  controller: _blankControllers[i],
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: '答案1 | 答案2',
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
              ),
              if (_blankControllers.length > 1)
                IconButton(
                  tooltip: '移除第 ${i + 1} 空',
                  onPressed: () => _removeBlank(i),
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _addBlank,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('添加填空'),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    final available = size.height - MediaQuery.viewInsetsOf(context).bottom;
    final width = size.width > 660
        ? 560.0
        : (size.width - 96).clamp(240.0, 560.0).toDouble();
    final height = (available - 190).clamp(200.0, 560.0).toDouble();
    return AlertDialog(
      title: Text('编辑第 ${widget.number} 题'),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: SizedBox(
        width: width,
        height: height,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(width: 60, child: Text('题型', style: TextStyle(fontSize: 12, color: t.colors.text2))),
                  Expanded(
                    child: DropdownButton<PracticeQuestionType>(
                      value: _type,
                      isExpanded: true,
                      items: [
                        for (final type in PracticeQuestionType.values)
                          DropdownMenuItem(
                            value: type,
                            child: Text(type.label),
                          ),
                      ],
                      onChanged: _changeType,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              NativeTextField(
                controller: _chapterController,
                decoration: const InputDecoration(labelText: '章节', isDense: true),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 8),
              NativeTextField(
                controller: _stemController,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: '题干', isDense: true),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 10),
              if (_type.isChoice) ..._choiceFields(t),
              if (_type == PracticeQuestionType.judge) ...[
                Text('判断答案', style: TextStyle(fontSize: 12, color: t.colors.text2)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('正确'),
                      selected: _judgeAnswer == true,
                      onSelected: (_) => setState(() {
                        _judgeAnswer = true;
                        _error = null;
                      }),
                    ),
                    ChoiceChip(
                      label: const Text('错误'),
                      selected: _judgeAnswer == false,
                      onSelected: (_) => setState(() {
                        _judgeAnswer = false;
                        _error = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (_type == PracticeQuestionType.fill) ..._blankFields(t),
              if (_type == PracticeQuestionType.subjective) ...[
                NativeTextField(
                  controller: _referenceController,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: '参考答案',
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 8),
                NativeTextField(
                  controller: _pointsController,
                  minLines: 2,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: '评分要点（每行一条）',
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 8),
                NativeTextField(
                  controller: _maxScoreController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: '满分',
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 8),
              ],
              NativeTextField(
                controller: _explanationController,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '解析（可选）',
                  isDense: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  '需要修正：$_error',
                  style: TextStyle(fontSize: 12, color: t.colors.danger),
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存修改')),
      ],
    );
  }
}
