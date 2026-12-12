import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'cloze.dart';
import 'cloze_view.dart';
import 'models.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, this.cardId});

  final int? cardId;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  final _front = TextEditingController();
  final _back = TextEditingController();
  final _cloze = TextEditingController();
  final _tags = TextEditingController();
  final _question = TextEditingController();
  final List<TextEditingController> _options = [
    TextEditingController(),
    TextEditingController(),
  ];
  int _answer = 0;
  NoteModelType _modelType = NoteModelType.basic;
  bool _saving = false;
  bool _loading = false;

  bool get _isEditing => widget.cardId != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) _load(widget.cardId!);
  }

  Future<void> _load(int cardId) async {
    setState(() => _loading = true);
    final card = await ref.read(cardRepositoryProvider).findCard(cardId);
    if (!mounted) return;
    setState(() {
      if (card != null) {
        _modelType = card.modelType;
        _front.text = card.front;
        _back.text = card.back;
        _cloze.text = card.clozeText;
        _tags.text = card.tags.join(', ');
        if (card.modelType == NoteModelType.choice) {
          _question.text = card.choiceQuestion;
          _answer = card.choiceAnswer;
          if (card.choiceOptions.isNotEmpty) {
            for (final controller in _options) {
              controller.dispose();
            }
            _options
              ..clear()
              ..addAll(
                card.choiceOptions.map(
                  (option) => TextEditingController(text: option),
                ),
              );
          }
        }
      }
      _loading = false;
    });
  }

  @override
  void dispose() {
    _front.dispose();
    _back.dispose();
    _cloze.dispose();
    _tags.dispose();
    _question.dispose();
    for (final controller in _options) {
      controller.dispose();
    }
    super.dispose();
  }

  ClozeTemplate? _tryParseCloze() {
    try {
      return ClozeTemplate.parse(_cloze.text);
    } on ClozeParseException {
      return null;
    }
  }

  void _wrapSelection() {
    final selection = _cloze.selection;
    if (!selection.isValid || selection.isCollapsed) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('先在文本里选中要挖空的词')));
      return;
    }
    // 新编号 = 现有最大编号 + 1；解析失败时退化为正则扫描。
    var maxOrd = 0;
    final template = _tryParseCloze();
    if (template != null) {
      maxOrd = template.ords.last;
    } else {
      for (final match in RegExp(r'\{\{c(\d+)::').allMatches(_cloze.text)) {
        final value = int.tryParse(match.group(1) ?? '') ?? 0;
        if (value > maxOrd) maxOrd = value;
      }
    }
    final next = maxOrd + 1;
    final text = _cloze.text;
    final start = selection.start;
    final end = selection.end;
    final wrapped =
        '${text.substring(0, start)}{{c$next::${text.substring(start, end)}}}${text.substring(end)}';
    setState(() {
      _cloze.value = TextEditingValue(
        text: wrapped,
        selection: TextSelection.collapsed(
          offset: start + '{{c$next::'.length + (end - start),
        ),
      );
    });
  }

  Future<void> _save() async {
    final deck = ref.read(currentDeckProvider);
    if (deck == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先创建科目')));
      return;
    }

    final isCloze = _modelType == NoteModelType.cloze;
    final isChoice = _modelType == NoteModelType.choice;
    ClozeTemplate? template;
    List<String>? options;
    if (isChoice) {
      options = _options.map((controller) => controller.text.trim()).toList();
      if (_question.text.trim().isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('题干不能为空')));
        return;
      }
      if (options.length < 2 || options.any((option) => option.isEmpty)) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('至少要有两个非空选项')));
        return;
      }
      if (_answer < 0 || _answer >= options.length) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请选中正确答案')));
        return;
      }
    } else if (isCloze) {
      try {
        template = ClozeTemplate.parse(_cloze.text);
      } on ClozeParseException catch (e) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
        return;
      }
      if (template.ords.isEmpty) return;
    } else if (_front.text.trim().isEmpty || _back.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('正面和背面都不能为空')));
      return;
    }

    setState(() => _saving = true);
    final tags = _tags.text
        .split(RegExp('[,，]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final repo = ref.read(cardRepositoryProvider);
    if (!_isEditing) {
      if (isCloze) {
        await repo.createClozeNote(
          deckId: deck.id,
          text: _cloze.text.trim(),
          tags: tags,
        );
      } else if (isChoice) {
        await repo.createChoiceNote(
          deckId: deck.id,
          question: _question.text.trim(),
          options: options!,
          answer: _answer,
          tags: tags,
        );
      } else {
        await repo.createBasicCard(
          deckId: deck.id,
          front: _front.text.trim(),
          back: _back.text.trim(),
          tags: tags,
        );
      }
    } else if (isCloze) {
      await repo.updateClozeNote(
        cardId: widget.cardId!,
        text: _cloze.text.trim(),
        tags: tags,
      );
    } else if (isChoice) {
      await repo.updateChoiceNote(
        cardId: widget.cardId!,
        question: _question.text.trim(),
        options: options!,
        answer: _answer,
        tags: tags,
      );
    } else {
      await repo.updateBasicCard(
        cardId: widget.cardId!,
        front: _front.text.trim(),
        back: _back.text.trim(),
        tags: tags,
      );
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ref.read(dataRevisionProvider.notifier).bump();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(AppStrings.cardSaved)));
    // /editor 是 shell 的一个 tab（没有可 pop 的栈），保存后统一回卡库，避免停在空表单上。
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/library');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: _isEditing ? '编辑卡片' : AppStrings.newCard,
                  showBack: true,
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : ContentWidth(
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            children: [
                              if (!_isEditing) ...[
                                const _FieldLabel(AppStrings.cardTypeLabel),
                                SegmentedButton<NoteModelType>(
                                  segments: const [
                                    ButtonSegment(
                                      value: NoteModelType.basic,
                                      label: Text('正反面'),
                                      icon: Icon(
                                        Icons.crop_16_9_outlined,
                                        size: 16,
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: NoteModelType.cloze,
                                      label: Text('填空'),
                                      icon: Icon(
                                        Icons.format_color_text,
                                        size: 16,
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: NoteModelType.choice,
                                      label: Text('选择'),
                                      icon: Icon(Icons.checklist, size: 16),
                                    ),
                                  ],
                                  selected: {_modelType},
                                  showSelectedIcon: false,
                                  onSelectionChanged: (value) =>
                                      setState(() => _modelType = value.first),
                                ),
                                const SizedBox(height: 20),
                              ],
                              if (_modelType == NoteModelType.basic)
                                ..._basicFields()
                              else if (_modelType == NoteModelType.cloze)
                                ..._clozeFields(t)
                              else
                                ..._choiceFields(t),
                              const SizedBox(height: 20),
                              const _FieldLabel('标签（逗号分隔，可选）'),
                              TextField(
                                controller: _tags,
                                decoration: const InputDecoration(
                                  hintText: '例：语法, 易错',
                                ),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: _saving
                                          ? null
                                          : () => context.pop(),
                                      child: const Text(AppStrings.cancel),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: _saving ? null : _save,
                                      child: Text(
                                        _saving ? '保存中…' : AppStrings.saveCard,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                switch (_modelType) {
                                  NoteModelType.cloze =>
                                    '每个 {{cN::答案}} 会派生一张卡片；填空卡不支持嵌套挖空。',
                                  NoteModelType.choice =>
                                    '每个选项一行；正确项只影响判分，不改调度。',
                                  NoteModelType.basic =>
                                    '正反面卡片一张一行；填空/选择请切到对应类型。',
                                },
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.colors.hint,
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
    );
  }

  List<Widget> _basicFields() => [
    const _FieldLabel(AppStrings.frontLabel),
    TextField(
      controller: _front,
      maxLines: 4,
      minLines: 3,
      textInputAction: TextInputAction.newline,
      decoration: const InputDecoration(hintText: '写下问题…'),
    ),
    const SizedBox(height: 20),
    const _FieldLabel(AppStrings.backLabel),
    TextField(
      controller: _back,
      maxLines: 6,
      minLines: 3,
      decoration: const InputDecoration(hintText: '写下答案…'),
    ),
  ];

  List<Widget> _choiceFields(PaperTheme t) => [
    const _FieldLabel('题干'),
    TextField(
      controller: _question,
      maxLines: 3,
      minLines: 2,
      decoration: const InputDecoration(hintText: '写下问题…'),
    ),
    const SizedBox(height: 20),
    Row(
      children: [
        const _FieldLabel('选项（2–6 个，选中正确答案）'),
        const Spacer(),
        TextButton.icon(
          onPressed: _options.length < 6 ? _addOption : null,
          icon: const Icon(Icons.add, size: 16),
          label: const Text('添加选项'),
        ),
      ],
    ),
    RadioGroup<int>(
      groupValue: _answer,
      onChanged: (value) {
        if (value == null) return;
        setState(() => _answer = value);
      },
      child: Column(
        children: [
          for (var i = 0; i < _options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Radio<int>(value: i),
                  Expanded(
                    child: TextField(
                      controller: _options[i],
                      decoration: InputDecoration(hintText: '选项 ${i + 1}'),
                    ),
                  ),
                  IconButton(
                    tooltip: '删除选项',
                    onPressed: _options.length > 2
                        ? () => _removeOption(i)
                        : null,
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 6),
    Text(
      '选项顺序即展示顺序；答案只影响判分，不改变 FSRS 调度。',
      style: TextStyle(fontSize: 11, color: t.colors.hint),
    ),
  ];

  void _addOption() {
    setState(() => _options.add(TextEditingController()));
  }

  void _removeOption(int index) {
    setState(() {
      _options.removeAt(index).dispose();
      if (_answer >= _options.length) {
        _answer = _options.length - 1;
      } else if (_answer > index) {
        _answer -= 1;
      }
    });
  }

  List<Widget> _clozeFields(PaperTheme t) {
    final template = _tryParseCloze();
    final count = template?.ords.length ?? 0;
    return [
      const _FieldLabel('填空文本'),
      TextField(
        controller: _cloze,
        maxLines: 12,
        minLines: 4,
        textInputAction: TextInputAction.newline,
        decoration: const InputDecoration(
          hintText: '例：记忆力是{{c1::核心}}，遗忘是{{c2::常态}}。',
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          OutlinedButton.icon(
            onPressed: _wrapSelection,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('挖空选中文字'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              template == null ? '格式还不合法（缺答案 / 未闭合 / 嵌套）' : '将生成 $count 张卡片',
              style: TextStyle(
                fontSize: 12,
                color: template == null ? t.colors.warning : t.colors.text3,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      if (template != null)
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '第 1 张卡的正面预览',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const SizedBox(height: 8),
              ClozeRichText(
                template: template,
                targetOrd: template.ords.first,
                showAnswer: false,
                baseStyle: const TextStyle(
                  fontSize: 16,
                  height: 1.7,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: t.colors.text3,
        ),
      ),
    );
  }
}
