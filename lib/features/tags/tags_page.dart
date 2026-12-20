import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../decks/models.dart';
import 'tag_repository.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// /tags：当前科目的标签管理（重命名/合并/删除，附录 F）。
class TagsPage extends ConsumerStatefulWidget {
  const TagsPage({super.key});

  @override
  ConsumerState<TagsPage> createState() => _TagsPageState();
}

class _TagsPageState extends ConsumerState<TagsPage> {
  late Future<List<TagUsage>> _future;

  /// 重命名对话框共用；在页面销毁时释放，避免对话框退场动画期间提前 dispose
  /// 触发 ChangeNotifier「_dependents.isEmpty」断言。
  final _renameController = TextEditingController();

  @override
  void dispose() {
    _renameController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<TagUsage>> _load() async {
    final deck = ref.read(currentDeckProvider);
    if (deck == null) return const [];
    return ref.read(tagRepositoryProvider).list(deck.id);
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _rename(Deck deck, TagUsage usage) async {
    _renameController
      ..text = usage.tag
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: usage.tag.length,
      );
    final target = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重命名标签'),
        content: NativeTextField(
          controller: _renameController,
          autofocus: true,
          decoration: const InputDecoration(hintText: '新的标签名'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, _renameController.text.trim()),
            child: const Text(AppStrings.save),
          ),
        ],
      ),
    );
    if (target == null) return;
    try {
      final affected = await ref
          .read(tagRepositoryProvider)
          .rename(deckId: deck.id, from: usage.tag, to: target);
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(affected == 0 ? '没有变化' : '已更新 $affected 篇笔记的标签'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _remove(Deck deck, TagUsage usage) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除标签「${usage.tag}」？'),
        content: Text('会从 ${usage.noteCount} 篇笔记中移除该标签，卡片不会被删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final affected = await ref
          .read(tagRepositoryProvider)
          .remove(deckId: deck.id, tag: usage.tag);
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已从 $affected 篇笔记移除「${usage.tag}」')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: AppStrings.tagsTitle,
                  subtitle: deck?.name ?? '未选择科目',
                  showBack: true,
                ),
                Expanded(
                  child: FutureBuilder<List<TagUsage>>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final tags = snapshot.data!;
                      if (tags.isEmpty || deck == null) {
                        return const EmptyState(
                          icon: Icons.sell_outlined,
                          title: AppStrings.tagsEmpty,
                          hint: '在编辑器里给卡片加标签后，这里可以批量改名或删除。',
                        );
                      }
                      return ListView(
                        padding: contentPadding(context, bottom: 32),
                        children: [
                          Text(
                            '共 ${tags.length} 个标签；计数为「笔记数 / 派生卡片数」。',
                            style: TextStyle(
                              fontSize: 11,
                              color: t.colors.hint,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final usage in tags) ...[
                            PaperCard(
                              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          usage.tag,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${usage.noteCount} 篇笔记 · ${usage.cardCount} 张卡片',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: t.colors.hint,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '重命名',
                                    onPressed: () => _rename(deck, usage),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '删除标签',
                                    onPressed: () => _remove(deck, usage),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      );
                    },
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
