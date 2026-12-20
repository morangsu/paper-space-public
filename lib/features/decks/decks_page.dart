import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'deck_picker.dart';
import 'deck_tree.dart';
import 'models.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// 科目管理（v3.3 契约 §2.13 树形科目）。
///
/// 层级限 2 层：根科目可以有一层子科目，子科目不能再挂子科目。
/// 展开箭头 + 34px 缩进 + 左侧连接线表示层级；
/// 「⋯」给 新建子科目 / 移动到… / FSRS 参数 / 删除 四个动作。
class DecksPage extends ConsumerStatefulWidget {
  const DecksPage({super.key});

  @override
  ConsumerState<DecksPage> createState() => _DecksPageState();
}

class _DecksPageState extends ConsumerState<DecksPage> {
  /// 展开的根科目。默认全展开——刚进来就看见整棵树，
  /// 收起状态已知不持久化（契约里的原型也是），所以不写 app_settings。
  final Set<int> _expanded = {};
  bool _initialized = false;

  /// 各科卡数（直接属于该科的）。子科目合计在树里现算。
  Map<int, int> _counts = const {};

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final tree = ref.watch(deckTreeProvider);
    final current = ref.watch(currentDeckProvider);
    if (!_initialized && tree.decks.isNotEmpty) {
      _initialized = true;
      _expanded.addAll(tree.rootIds);
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCounts());
    }
    ref.listen(dataRevisionProvider, (_, _) => _loadCounts());

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: AppStrings.decksTitle,
                  showBack: true,
                  actions: [
                    IconButton(
                      tooltip: AppStrings.newDeck,
                      onPressed: () => _createOrEdit(),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text(
                    '科目最多两层：根科目可以挂子科目，子科目不能再往下分。'
                    '选中父科目复习时，子科目的卡一起进来。',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.6,
                      color: t.colors.hint,
                    ),
                  ),
                ),
                Expanded(
                  child: tree.decks.isEmpty
                      ? EmptyState(
                          icon: Icons.menu_book_outlined,
                          title: '还没有科目',
                          hint: '一个科目就是一个 Deck，卡片都装在科目里。',
                          action: FilledButton(
                            onPressed: () => _createOrEdit(),
                            child: const Text(AppStrings.newDeck),
                          ),
                        )
                      : ListView(
                          padding: contentPadding(context, bottom: 32),
                          children: [
                            for (final root in tree.roots) ...[
                              _rootRow(t, tree, root, current?.id),
                              if (_expanded.contains(root.id))
                                for (final child in tree.childrenOf(root.id))
                                  _childRow(t, tree, root, child, current?.id),
                              const SizedBox(height: 10),
                            ],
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

  Future<void> _loadCounts() async {
    final counts = await ref.read(deckRepositoryProvider).cardCountsByDeck();
    if (!mounted) return;
    setState(() => _counts = counts);
  }

  /// 某科（含子科目）的卡数。
  int _subtreeCount(DeckTree tree, int deckId) => tree
      .subtreeIds(deckId)
      .fold(0, (sum, id) => sum + (_counts[id] ?? 0));

  Widget _rootRow(PaperTheme t, DeckTree tree, Deck deck, int? currentId) {
    final children = tree.childrenOf(deck.id);
    final expanded = _expanded.contains(deck.id);
    return PaperCard(
      onTap: () => context.push('/deck/${deck.id}'),
      child: Row(
        children: [
          if (children.isNotEmpty)
            IconButton(
              tooltip: expanded ? '收起子科目' : '展开子科目',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => setState(() {
                if (!_expanded.remove(deck.id)) _expanded.add(deck.id);
              }),
              icon: Icon(
                expanded ? Icons.expand_more : Icons.chevron_right,
                size: 20,
              ),
            )
          else
            const SizedBox(width: 32),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              // 父科目用实心强调色，和子科目区分开：一眼能看出谁是根。
              color: children.isEmpty
                  ? t.colors.accentSoft
                  : t.colors.accent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              children.isEmpty ? Icons.menu_book_outlined : Icons.folder_outlined,
              size: 18,
              color: children.isEmpty
                  ? t.colors.accentStrong
                  : t.colors.onAccent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        deck.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (currentId == deck.id) ...[
                      const SizedBox(width: 8),
                      _CurrentBadge(t: t),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _metaLine(tree, deck, children.length),
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
                if (deck.configProblems.isNotEmpty)
                  Text(
                    '配置已回退默认值：${deck.configProblems.join('；')}',
                    style: TextStyle(fontSize: 11, color: t.colors.warning),
                  ),
              ],
            ),
          ),
          _menuButton(deck, tree),
        ],
      ),
    );
  }

  Widget _childRow(
    PaperTheme t,
    DeckTree tree,
    Deck parent,
    Deck deck,
    int? currentId,
  ) {
    return Padding(
      // 34px 缩进 + 左侧连接线（契约 §2.13）。
      padding: const EdgeInsets.only(left: 34, bottom: 6),
      child: CustomPaint(
        painter: _TreeConnectorPainter(color: t.colors.border),
        child: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: PaperCard(
            onTap: () => context.push('/deck/${deck.id}'),
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: t.colors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.subdirectory_arrow_right,
                    size: 15,
                    color: t.colors.accentStrong,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              deck.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (currentId == deck.id) ...[
                            const SizedBox(width: 8),
                            _CurrentBadge(t: t),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '属于 ${parent.name} · ${_counts[deck.id] ?? 0} 张',
                        style: TextStyle(fontSize: 11, color: t.colors.hint),
                      ),
                    ],
                  ),
                ),
                _menuButton(deck, tree),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 副行：卡数放最前（最常看的数），再是限额与子科目数。
  ///
  /// 卡数不单独挂在行尾：手机宽度下它会和折行的副行抢空间，
  /// 真机上「9 张」就跑到过「复习 200」中间。
  String _metaLine(DeckTree tree, Deck deck, int childCount) {
    final parts = <String>[
      '${_subtreeCount(tree, deck.id)} 张',
      '每日新卡 ${deck.config.newPerDay}',
      '复习 ${deck.config.reviewPerDay}',
      '记忆率 ${(deck.config.desiredRetention * 100).round()}%',
      if (childCount > 0) '$childCount 个子科目',
    ];
    return parts.join(' · ');
  }

  Widget _menuButton(Deck deck, DeckTree tree) {
    final isRoot = deck.parentId == null;
    final childCount = tree.childCount(deck.id);
    return PopupMenuButton<String>(
      tooltip: '更多',
      icon: const Icon(Icons.more_horiz, size: 20),
      onSelected: (value) => _runMenu(value, deck, tree),
      itemBuilder: (context) => [
        if (isRoot)
          const PopupMenuItem(value: 'child', child: Text('新建子科目')),
        if (!(isRoot && childCount > 0))
          const PopupMenuItem(value: 'move', child: Text('移动到…')),
        const PopupMenuItem(value: 'fsrs', child: Text('FSRS 参数')),
        PopupMenuItem(
          value: 'delete',
          child: Text(
            childCount > 0 ? '删除（连同 $childCount 个子科目）' : '删除',
          ),
        ),
      ],
    );
  }

  Future<void> _runMenu(String value, Deck deck, DeckTree tree) async {
    switch (value) {
      case 'child':
        await _createOrEdit(parent: deck);
      case 'move':
        await _move(deck, tree);
      case 'fsrs':
        await context.push('/deck/${deck.id}/settings');
      case 'delete':
        await _delete(deck, tree);
    }
  }

  Future<void> _createOrEdit({Deck? parent}) async {
    final controller = TextEditingController();
    final title = parent == null
        ? AppStrings.newDeck
        : '在「${parent.name}」下新建子科目';
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (parent != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '子科目可以有自己的 FSRS 参数；选中父科目复习时它的卡会一起进来。',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: PaperTheme.of(context).colors.hint,
                  ),
                ),
              ),
            NativeTextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: AppStrings.deckName),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text(AppStrings.save),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final deck = await ref
        .read(decksProvider.notifier)
        .create(name, parentId: parent?.id);
    if (parent == null) {
      setState(() => _expanded.add(deck.id));
    } else {
      setState(() => _expanded.add(parent.id));
    }
    await ref.read(settingsProvider.notifier).selectDeck(deck.id);
    await _loadCounts();
  }

  Future<void> _move(Deck deck, DeckTree tree) async {
    final picked = await showDeckTreePicker(
      context,
      tree: tree,
      selectedId: deck.parentId,
      noneLabel: '移到顶层（不属于任何科目）',
      // 自己不能移到自己下面；有子科目的科目不能被挂到别处（会成三层）。
      excludeIds: {deck.id, ...tree.childrenOf(deck.id).map((c) => c.id)},
      title: '移动「${deck.name}」',
    );
    if (picked == null) return;
    try {
      final moved = await ref
          .read(decksProvider.notifier)
          .move(deck.id, picked.isNone ? null : picked.deckId);
      if (!moved) return;
      if (picked.deckId != null) {
        setState(() => _expanded.add(picked.deckId!));
      }
      _toast('已移动');
    } catch (e) {
      // 拒绝要看得见：静默失败会让人以为点了没反应。
      _toast(e is StateError ? e.message : '$e');
    }
  }

  Future<void> _delete(Deck deck, DeckTree tree) async {
    final childCount = tree.childCount(deck.id);
    final cards = _subtreeCount(tree, deck.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除「${deck.name}」？'),
        content: Text(
          childCount == 0
              ? '科目连同它的 $cards 张卡会进回收站，可以恢复。'
              : '会连同 $childCount 个子科目一起进回收站（共 $cards 张卡）。可以恢复。',
        ),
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
    if (ok != true) return;
    final removed = await ref.read(decksProvider.notifier).archive(deck.id);
    _toast(removed == 0 ? '已移入回收站' : '已连同 $removed 个子科目移入回收站');
    await _loadCounts();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

class _CurrentBadge extends StatelessWidget {
  const _CurrentBadge({required this.t});

  final PaperTheme t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: t.colors.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '当前',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: t.colors.accentStrong,
        ),
      ),
    );
  }
}

/// 子科目左侧的连接线：竖线 + 指向卡片的小横线。
class _TreeConnectorPainter extends CustomPainter {
  const _TreeConnectorPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    // 竖线从顶边到卡片中线，横线连到卡片左缘。
    final midY = size.height / 2;
    canvas.drawLine(Offset.zero, Offset(0, midY), paint);
    canvas.drawLine(Offset(0, midY), Offset(10, midY), paint);
  }

  @override
  bool shouldRepaint(_TreeConnectorPainter old) => old.color != color;
}
