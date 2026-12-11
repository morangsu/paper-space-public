import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, this.cardId});

  final int? cardId;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  final _front = TextEditingController();
  final _back = TextEditingController();
  final _tags = TextEditingController();
  bool _saving = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.cardId != null) _load(widget.cardId!);
  }

  Future<void> _load(int cardId) async {
    setState(() => _loading = true);
    final card = await ref.read(cardRepositoryProvider).findCard(cardId);
    if (!mounted) return;
    setState(() {
      _front.text = card?.front ?? '';
      _back.text = card?.back ?? '';
      _tags.text = card?.tags.join(', ') ?? '';
      _loading = false;
    });
  }

  @override
  void dispose() {
    _front.dispose();
    _back.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final deck = ref.read(currentDeckProvider);
    if (deck == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先创建科目')));
      return;
    }
    if (_front.text.trim().isEmpty || _back.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('正面和背面都不能为空')));
      return;
    }
    setState(() => _saving = true);
    final tags = _tags.text
        .split(RegExp('[,，]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final repo = ref.read(cardRepositoryProvider);
    if (widget.cardId == null) {
      await repo.createBasicCard(deckId: deck.id, front: _front.text.trim(), back: _back.text.trim(), tags: tags);
    } else {
      await repo.updateBasicCard(cardId: widget.cardId!, front: _front.text.trim(), back: _back.text.trim(), tags: tags);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(AppStrings.cardSaved)));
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
                  title: widget.cardId == null ? AppStrings.newCard : '编辑卡片',
                  showBack: true,
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          children: [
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
                            const SizedBox(height: 20),
                            const _FieldLabel('标签（逗号分隔，可选）'),
                            TextField(
                              controller: _tags,
                              decoration: const InputDecoration(hintText: '例：语法, 易错'),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _saving ? null : () => context.pop(),
                                    child: const Text(AppStrings.cancel),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: _saving ? null : _save,
                                    child: Text(_saving ? '保存中…' : AppStrings.saveCard),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'V1 只启用正反面卡片；填空/选择类型已在表结构留位。',
                              style: TextStyle(fontSize: 12, color: t.colors.hint),
                            ),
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
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.colors.text3),
      ),
    );
  }
}
