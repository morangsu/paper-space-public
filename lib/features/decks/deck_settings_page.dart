import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../review/fsrs_parameters.dart';
import '../review/review_input_mode.dart';
import 'models.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

class DeckSettingsPage extends ConsumerStatefulWidget {
  const DeckSettingsPage({super.key, required this.deckId});

  final int deckId;

  @override
  ConsumerState<DeckSettingsPage> createState() => _DeckSettingsPageState();
}

class _DeckSettingsPageState extends ConsumerState<DeckSettingsPage> {
  DeckConfig? _config;
  late TextEditingController _steps;
  late TextEditingController _relearn;
  late bool _autoBury;
  late int _leechThreshold;
  late LeechAction _leechAction;
  DeckConfig? _preApplyConfig;

  @override
  void initState() {
    super.initState();
    final decks = ref.read(decksProvider).valueOrNull ?? const <Deck>[];
    final deck = decks.where((d) => d.id == widget.deckId).firstOrNull;
    _config = deck?.config ?? DeckConfig.defaults;
    _steps = TextEditingController(text: _config!.learningStepsMin.join(', '));
    _relearn = TextEditingController(text: _config!.relearnStepsMin.join(', '));
    _autoBury = _config!.autoBurySiblings;
    _leechThreshold = _config!.leechThreshold;
    _leechAction = _config!.leechAction;
  }

  @override
  void dispose() {
    _steps.dispose();
    _relearn.dispose();
    super.dispose();
  }

  List<int>? _parseSteps(String raw) {
    final parts = raw.split(RegExp('[,，\\s]+')).where((s) => s.isNotEmpty);
    final out = <int>[];
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value <= 0 || value > 1440) return null;
      out.add(value);
    }
    return out.isEmpty ? null : out;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _importWeights() async {
    final result = await showDialog<List<double>>(
      context: context,
      builder: (dialogContext) => _ImportWeightsDialog(
        initialText: encodeFsrsParameters(
          effectiveFsrsParameters(_config!.fsrsParameters),
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _config = _config!.copyWith(fsrsParameters: result);
      _preApplyConfig = null;
    });
    _toast('已导入 21 个权重，点「保存」生效');
  }

  Future<void> _copyWeights() async {
    final text = encodeFsrsParameters(
      effectiveFsrsParameters(_config!.fsrsParameters),
    );
    await Clipboard.setData(ClipboardData(text: text));
    _toast('已复制当前 21 个权重');
  }

  void _resetDefaultWeights() {
    if (_config!.fsrsParameters == null) return;
    setState(() {
      _config = _config!.copyWith(clearFsrsParameters: true);
      _preApplyConfig = null;
    });
    _toast('已恢复默认权重，点「保存」生效');
  }

  Future<void> _openOptimizer() async {
    final applied = await context.push<DeckConfig>(
      '/deck/${widget.deckId}/fsrs',
      extra: _config,
    );
    if (applied == null || !mounted) return;
    setState(() {
      _preApplyConfig = _config;
      _config = applied;
    });
    _toast('已应用训练参数并保存；可点「撤销上次应用」恢复原配置');
  }

  Future<void> _undoApplied() async {
    final previous = _preApplyConfig;
    if (previous == null) return;
    try {
      await ref
          .read(decksProvider.notifier)
          .updateConfig(widget.deckId, previous);
      if (!mounted) return;
      setState(() {
        _config = previous;
        _preApplyConfig = null;
      });
      _toast('已撤销上次应用并恢复之前的权重');
    } catch (e) {
      _toast('撤销失败：$e');
    }
  }

  Future<void> _save() async {
    final steps = _parseSteps(_steps.text);
    final relearn = _parseSteps(_relearn.text);
    if (steps == null || relearn == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('步骤必须是正整数分钟，用逗号分隔')));
      return;
    }
    final config = _config!.copyWith(
      learningStepsMin: steps,
      relearnStepsMin: relearn,
      autoBurySiblings: _autoBury,
      leechThreshold: _leechThreshold,
      leechAction: _leechAction,
    );
    await ref.read(decksProvider.notifier).updateConfig(widget.deckId, config);
    if (!mounted) return;
    setState(() => _preApplyConfig = null);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已保存')));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final config = _config;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final globalMode = settings?.reviewInputMode ?? ReviewInputMode.normal;
    final ttsEnabled = settings?.ttsEnabled == true;
    if (config == null) {
      return const Scaffold(body: EmptyState(title: '配置加载失败'));
    }
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(title: '学习参数', subtitle: '只影响这一个科目', showBack: true),
                Expanded(
                  child: ListView(
                    padding: contentPadding(context, bottom: 32),
                    children: [
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _label(
                              '目标记忆率',
                              '${(config.desiredRetention * 100).round()}%',
                              t,
                            ),
                            Slider(
                              value: config.desiredRetention,
                              min: 0.70,
                              max: 0.98,
                              divisions: 28,
                              label:
                                  '${(config.desiredRetention * 100).round()}%',
                              onChanged: (value) => setState(
                                () => _config = config.copyWith(
                                  desiredRetention: value,
                                ),
                              ),
                            ),
                            const Divider(),
                            _stepper('每日新卡上限', config.newPerDay, 0, 200, t, (
                              value,
                            ) {
                              setState(
                                () =>
                                    _config = config.copyWith(newPerDay: value),
                              );
                            }),
                            _stepper(
                              '每日复习上限',
                              config.reviewPerDay,
                              20,
                              2000,
                              t,
                              (value) {
                                setState(
                                  () => _config = config.copyWith(
                                    reviewPerDay: value,
                                  ),
                                );
                              },
                            ),
                            _stepper('单次会话上限', config.sessionCap, 5, 100, t, (
                              value,
                            ) {
                              setState(
                                () => _config = config.copyWith(
                                  sessionCap: value,
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PaperCard(
                        key: const ValueKey('deck-review-mode-card'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '复习输入模式',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '跟随全局（${globalMode.label}），或只为这个科目覆盖；复习页底部也可快速切换。',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.6,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  key: const ValueKey(
                                    'deck-review-mode-global',
                                  ),
                                  label: Text('跟随全局（${globalMode.label}）'),
                                  selected: config.reviewInputMode == null,
                                  onSelected: (_) => setState(
                                    () => _config = config.copyWith(
                                      clearReviewInputMode: true,
                                    ),
                                  ),
                                ),
                                for (final mode in ReviewInputMode.values)
                                  ChoiceChip(
                                    key: ValueKey(
                                      'deck-review-mode-${mode.wire}',
                                    ),
                                    label: Text(mode.label),
                                    selected: config.reviewInputMode == mode,
                                    onSelected:
                                        mode == ReviewInputMode.listening &&
                                            !ttsEnabled
                                        ? null
                                        : (_) => setState(
                                            () => _config = config.copyWith(
                                              reviewInputMode: mode,
                                            ),
                                          ),
                                  ),
                              ],
                            ),
                            if (!ttsEnabled)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  '听写需先在「设置 → 朗读与听写」中启用朗读。',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: t.colors.hint,
                                  ),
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
                            Text(
                              '学习步骤（分钟，逗号分隔）',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            NativeTextField(controller: _steps, native: false),
                            const SizedBox(height: 16),
                            Text(
                              '重学步骤（分钟）',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            NativeTextField(controller: _relearn, native: false),
                            const SizedBox(height: 12),
                            Text(
                              'FSRS 版本固定为 6；步骤内每次评分都会更新 S/D，同一天 Hard 不降低 S。权重可在下方导入或优化。',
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
                        key: const ValueKey('deck-fsrs-weights-card'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'FSRS 参数（高级）',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _config!.fsrsParameters == null
                                  ? '当前：默认 FSRS-6 权重'
                                  : '当前：自定义 FSRS-6 权重（21 个）',
                              key: const ValueKey('fsrs-weights-status'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '默认权重沿用 fsrs 2.0.1；自定义权重只影响本牌组（含子科目）。'
                              '可粘贴外部 FSRS-6 权重，或使用下方实验性优化器。',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.6,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton.icon(
                                  key: const ValueKey('fsrs-import-button'),
                                  onPressed: _importWeights,
                                  icon: const Icon(
                                    Icons.file_upload_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('导入权重'),
                                ),
                                OutlinedButton.icon(
                                  key: const ValueKey('fsrs-copy-button'),
                                  onPressed: _copyWeights,
                                  icon: const Icon(
                                    Icons.copy_all_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('复制当前权重'),
                                ),
                                TextButton(
                                  key: const ValueKey('fsrs-reset-button'),
                                  onPressed: _config!.fsrsParameters == null
                                      ? null
                                      : _resetDefaultWeights,
                                  child: const Text('恢复默认'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              key: const ValueKey('fsrs-optimizer-entry'),
                              onPressed: _openOptimizer,
                              icon: const Icon(
                                Icons.science_outlined,
                                size: 18,
                              ),
                              label: const Text('评估并优化参数（实验）'),
                            ),
                            if (_preApplyConfig != null) ...[
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '已应用训练参数并保存。',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: t.colors.text2,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    key: const ValueKey('fsrs-undo-apply'),
                                    onPressed: _undoApplied,
                                    child: const Text('撤销上次应用'),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '埋藏与 leech（V1.1）',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _autoBury,
                              onChanged: (value) =>
                                  setState(() => _autoBury = value),
                              title: const Text(
                                '评分后自动埋藏兄弟卡',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '同一条笔记的其它卡埋到明天 0 点（次日自动解除）。',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: t.colors.hint,
                                ),
                              ),
                            ),
                            const Divider(),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'leech 阈值（0 = 关闭）',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: _leechThreshold > 0
                                      ? () => setState(
                                          () => _leechThreshold =
                                              _leechThreshold - 1,
                                        )
                                      : null,
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    size: 20,
                                  ),
                                ),
                                Text(
                                  '$_leechThreshold',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: t.colors.accentStrong,
                                  ),
                                ),
                                IconButton(
                                  onPressed: _leechThreshold < 100
                                      ? () => setState(
                                          () => _leechThreshold =
                                              _leechThreshold + 1,
                                        )
                                      : null,
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '累计遗忘（lapses）达到阈值即永久标记 leech。',
                              style: TextStyle(
                                fontSize: 11,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 8),
                            RadioGroup<LeechAction>(
                              groupValue: _leechAction,
                              onChanged: (value) {
                                if (value == null) return;
                                setState(() => _leechAction = value);
                              },
                              child: Column(
                                children: [
                                  for (final action in LeechAction.values)
                                    RadioListTile<LeechAction>(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        action == LeechAction.suspend
                                            ? '达到阈值后挂起卡片'
                                            : '只打标记，不挂起',
                                      ),
                                      value: action,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(onPressed: _save, child: const Text('保存')),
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

  Widget _label(String label, String value, PaperTheme t) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: 13,
          color: t.colors.accentStrong,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );

  Widget _stepper(
    String label,
    int value,
    int min,
    int max,
    PaperTheme t,
    void Function(int) onChanged,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          onPressed: value > min
              ? () => onChanged(value - (label.contains('新卡') ? 5 : 10))
              : null,
          icon: const Icon(Icons.remove_circle_outline, size: 20),
        ),
        Text(
          '$value',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: t.colors.accentStrong,
          ),
        ),
        IconButton(
          onPressed: value < max
              ? () => onChanged(value + (label.contains('新卡') ? 5 : 10))
              : null,
          icon: const Icon(Icons.add_circle_outline, size: 20),
        ),
      ],
    ),
  );
}

class _ImportWeightsDialog extends StatefulWidget {
  const _ImportWeightsDialog({required this.initialText});

  final String initialText;

  @override
  State<_ImportWeightsDialog> createState() => _ImportWeightsDialogState();
}

class _ImportWeightsDialogState extends State<_ImportWeightsDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final parsed = parseFsrsParameters(_controller.text);
    if (parsed.error != null) {
      setState(() => _error = parsed.error);
      return;
    }
    Navigator.of(context).pop(parsed.parameters);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('导入 FSRS 权重'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '粘贴 21 个 FSRS-6 权重（JSON 数组或逗号/空格分隔）；越界或数量不符会被拒绝。',
              style: TextStyle(fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 10),
            NativeTextField(
              key: const ValueKey('fsrs-weights-input'),
              controller: _controller,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '0.212, 1.2931, ...',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const ValueKey('fsrs-weights-error'),
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('fsrs-weights-confirm'),
          onPressed: _confirm,
          child: const Text('导入'),
        ),
      ],
    );
  }
}
