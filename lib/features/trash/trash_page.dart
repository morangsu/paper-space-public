import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'trash_repository.dart';

class TrashPage extends ConsumerStatefulWidget {
  const TrashPage({super.key});

  @override
  ConsumerState<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends ConsumerState<TrashPage> {
  List<TrashItem>? _items;
  final Set<String> _selected = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await ref.read(trashRepositoryProvider).listItems();
    if (!mounted) return;
    setState(() {
      _items = items;
      _selected.removeWhere((key) => items.every((item) => item.key != key));
    });
  }

  Future<void> _restoreSelected() async {
    final repo = ref.read(trashRepositoryProvider);
    final items = (_items ?? const <TrashItem>[])
        .where((item) => _selected.contains(item.key))
        .toList();
    if (items.isEmpty) return;
    setState(() => _busy = true);
    final failures = <String>[];
    for (final item in items) {
      try {
        if (item.kind == TrashKind.deck) {
          await repo.restoreDeck(item.id);
        } else {
          await repo.restoreNote(item.id);
        }
      } catch (e) {
        failures.add('${item.title.isEmpty ? item.kind.name : item.title}：$e');
      }
    }
    await _load();
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selected.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failures.isEmpty
              ? '已恢复 ${items.length} 项'
              : '部分恢复失败：${failures.join('；')}',
        ),
      ),
    );
  }

  Future<void> _purgeSelected() async {
    final items = (_items ?? const <TrashItem>[])
        .where((item) => _selected.contains(item.key))
        .toList();
    if (items.isEmpty) return;
    var deleteLogs = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('彻底删除所选？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将物理删除 ${items.length} 项，不可恢复。',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: deleteLogs,
                onChanged: (value) =>
                    setDialogState(() => deleteLogs = value ?? false),
                title: const Text('同时清除复习日志', style: TextStyle(fontSize: 13)),
                subtitle: const Text(
                  '默认保留日志并把 card_id 置 NULL（归档，供后续调参）',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('彻底删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    final repo = ref.read(trashRepositoryProvider);
    for (final item in items) {
      if (item.kind == TrashKind.deck) {
        await repo.purgeDeck(item.id, deleteLogs: deleteLogs);
      } else {
        await repo.purgeNote(item.id, deleteLogs: deleteLogs);
      }
    }
    await _load();
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selected.clear();
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已彻底删除 ${items.length} 项')));
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final items = _items;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: '回收站',
                  subtitle: '软删除的内容会留在这里，可恢复或彻底删除',
                  showBack: true,
                  actions: [
                    IconButton(
                      tooltip: '刷新',
                      onPressed: _busy ? null : _load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Expanded(
                  child: items == null
                      ? const Center(child: CircularProgressIndicator())
                      : items.isEmpty
                      ? const EmptyState(
                          icon: Icons.delete_outline,
                          title: '回收站是空的',
                          hint: '在卡库或科目管理里删除的内容会先进入这里。',
                        )
                      : ListView(
                          padding: contentPadding(context, bottom: 24),
                          children: [
                            for (final item in items) ...[
                              _TrashTile(
                                item: item,
                                selected: _selected.contains(item.key),
                                onChanged: (value) {
                                  setState(() {
                                    if (value == true) {
                                      _selected.add(item.key);
                                    } else {
                                      _selected.remove(item.key);
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                ),
                if (_selected.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                    decoration: BoxDecoration(
                      color: t.colors.surface,
                      border: Border(top: BorderSide(color: t.colors.border)),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '已选 ${_selected.length} 项',
                          style: TextStyle(fontSize: 12, color: t.colors.hint),
                        ),
                        const Spacer(),
                        OutlinedButton(
                          onPressed: _busy ? null : _restoreSelected,
                          child: const Text('恢复所选'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: t.colors.danger,
                          ),
                          onPressed: _busy ? null : _purgeSelected,
                          child: const Text('彻底删除'),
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

class _TrashTile extends StatelessWidget {
  const _TrashTile({
    required this.item,
    required this.selected,
    required this.onChanged,
  });

  final TrashItem item;
  final bool selected;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final isDeck = item.kind == TrashKind.deck;
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      child: Row(
        children: [
          Checkbox(value: selected, onChanged: onChanged),
          Icon(
            isDeck ? Icons.menu_book_outlined : Icons.style_outlined,
            size: 18,
            color: t.colors.text3,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isDeck
                      ? item.title
                      : (item.title.isEmpty ? '（无正面内容）' : item.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isDeck
                      ? '科目 · 含 ${item.cardCount} 条笔记'
                      : '${item.deckName} · ${item.subtitle.isEmpty ? '（无背面内容）' : item.subtitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            relativeDayLabel(item.deletedAt, DateTime.now()),
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ],
      ),
    );
  }
}
