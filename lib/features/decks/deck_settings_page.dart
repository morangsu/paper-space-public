import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'models.dart';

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

  @override
  void initState() {
    super.initState();
    final decks = ref.read(decksProvider).valueOrNull ?? const <Deck>[];
    final deck = decks.where((d) => d.id == widget.deckId).firstOrNull;
    _config = deck?.config ?? DeckConfig.defaults;
    _steps = TextEditingController(text: _config!.learningStepsMin.join(', '));
    _relearn = TextEditingController(text: _config!.relearnStepsMin.join(', '));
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

  Future<void> _save() async {
    final steps = _parseSteps(_steps.text);
    final relearn = _parseSteps(_relearn.text);
    if (steps == null || relearn == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('步骤必须是正整数分钟，用逗号分隔')));
      return;
    }
    final config = _config!.copyWith(learningStepsMin: steps, relearnStepsMin: relearn);
    await ref.read(decksProvider.notifier).updateConfig(widget.deckId, config);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已保存')));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final config = _config;
    if (config == null) return const Scaffold(body: EmptyState(title: '配置加载失败'));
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    children: [
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _label('目标记忆率', '${(config.desiredRetention * 100).round()}%', t),
                            Slider(
                              value: config.desiredRetention,
                              min: 0.70,
                              max: 0.98,
                              divisions: 28,
                              label: '${(config.desiredRetention * 100).round()}%',
                              onChanged: (value) => setState(() => _config = config.copyWith(desiredRetention: value)),
                            ),
                            const Divider(),
                            _stepper('每日新卡上限', config.newPerDay, 0, 200, t, (value) {
                              setState(() => _config = config.copyWith(newPerDay: value));
                            }),
                            _stepper('每日复习上限', config.reviewPerDay, 20, 2000, t, (value) {
                              setState(() => _config = config.copyWith(reviewPerDay: value));
                            }),
                            _stepper('单次会话上限', config.sessionCap, 5, 100, t, (value) {
                              setState(() => _config = config.copyWith(sessionCap: value));
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PaperCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('学习步骤（分钟，逗号分隔）', style: TextStyle(fontSize: 12, color: t.colors.hint)),
                            const SizedBox(height: 8),
                            TextField(controller: _steps),
                            const SizedBox(height: 16),
                            Text('重学步骤（分钟）', style: TextStyle(fontSize: 12, color: t.colors.hint)),
                            const SizedBox(height: 8),
                            TextField(controller: _relearn),
                            const SizedBox(height: 12),
                            Text(
                              'FSRS 版本固定为 6；步骤内每次评分都会更新 S/D，同一天 Hard 不降低 S。',
                              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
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
      Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
      Text(value, style: TextStyle(fontSize: 13, color: t.colors.accentStrong, fontWeight: FontWeight.w600)),
    ],
  );

  Widget _stepper(String label, int value, int min, int max, PaperTheme t, void Function(int) onChanged) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        IconButton(onPressed: value > min ? () => onChanged(value - (label.contains('新卡') ? 5 : 10)) : null, icon: const Icon(Icons.remove_circle_outline, size: 20)),
        Text('$value', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.colors.accentStrong)),
        IconButton(onPressed: value < max ? () => onChanged(value + (label.contains('新卡') ? 5 : 10)) : null, icon: const Icon(Icons.add_circle_outline, size: 20)),
      ],
    ),
  );
}
