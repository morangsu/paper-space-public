import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../app/app_shell.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../ai/ai_entry.dart';
import '../decks/deck_picker.dart';
import '../decks/deck_tree.dart';
import '../decks/models.dart';
import 'media_store.dart';
import 'media_view.dart';
import 'models.dart';

typedef _LibraryData = ({
  List<CardItem> cards,
  CardStats stats,
  List<String> tags,
});

/// 契约 §7.1：卡库顶栏 6 个操作，手机 3×2、≥1024 一排 6。
enum _LibraryAction {
  tags('标签', Icons.sell_outlined),
  stats('统计', Icons.bar_chart),
  decks('科目', Icons.folder_outlined),
  import('导入', Icons.file_download_outlined),
  trash('回收站', Icons.delete_outline),
  filter('筛选', Icons.filter_alt_outlined);

  const _LibraryAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// 列表 / 网格（契约 §3.3）。
enum _ViewMode { list, grid }

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  String _query = '';
  final Set<String> _selectedTags = {};
  Future<_LibraryData>? _future;

  _ViewMode _mode = _ViewMode.list;

  /// 多选：长按 500ms 进入（契约 §7.7），进入后单击切换勾选。
  bool _selectionMode = false;
  final Set<int> _selectedCardIds = {};

  /// 只看收藏（v3.8 契约 §2.16）。顶栏「卡库」右边的星星按钮切它。
  bool _starredOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  void _reload() {
    final deck = ref.read(currentDeckProvider);
    setState(() {
      _future = deck == null
          ? Future.value((
              cards: <CardItem>[],
              stats: const CardStats(
                total: 0,
                due: 0,
                newCards: 0,
                learning: 0,
              ),
              tags: <String>[],
            ))
          : _load(deck);
    });
  }

  Future<_LibraryData> _load(Deck deck) async {
    final repo = ref.read(cardRepositoryProvider);
    // v3.3 契约 §2.14：选父科目时显示其下所有卡（含子科目）。
    final scope = ref.read(cardScopeIdsProvider);
    final cards = await repo.listCards(
      deckId: deck.id,
      deckIds: scope,
      query: _query,
      tags: _selectedTags.toList(),
    );
    final stats = await repo.stats(
      deckId: deck.id,
      deckIds: scope,
      now: DateTime.now().toUtc(),
    );
    final tags = await repo.availableTags(deck.id, deckIds: scope);
    // v3.8：只看收藏。筛选放在内存里做——
    // starredCardIds 是一次索引查询，listCards 已经把这一屏的卡都取回来了，
    // 再回库按 id 取一遍纯属多此一举。
    final visible = _starredOnly
        ? [for (final c in cards) if (c.starred) c]
        : cards;
    return (cards: visible, stats: stats, tags: tags);
  }

  void _toggleTag(String tag) {
    if (_selectedTags.contains(tag)) {
      _selectedTags.remove(tag);
    } else {
      _selectedTags.add(tag);
    }
    _reload();
  }

  void _enterSelection(int cardId) {
    setState(() {
      _selectionMode = true;
      _selectedCardIds
        ..clear()
        ..add(cardId);
    });
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selectedCardIds.clear();
    });
  }

  void _toggleSelection(int cardId) {
    setState(() {
      if (!_selectedCardIds.remove(cardId)) _selectedCardIds.add(cardId);
      if (_selectedCardIds.isEmpty) _selectionMode = false;
    });
  }

  Future<void> _runAction(_LibraryAction action) async {
    switch (action) {
      case _LibraryAction.tags:
        context.push('/tags');
      case _LibraryAction.stats:
        context.push('/stats');
      case _LibraryAction.decks:
        context.push('/decks');
      case _LibraryAction.import:
        context.push('/import');
      case _LibraryAction.trash:
        context.push('/trash');
      case _LibraryAction.filter:
        setState(() {
          _mode = _mode == _ViewMode.list ? _ViewMode.grid : _ViewMode.list;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    ref.listen(dataRevisionProvider, (_, _) => _reload());
    ref.listen(currentDeckProvider, (previous, next) {
      if (previous?.id == next?.id) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    });
    final deck = ref.watch(currentDeckProvider);

    return Scaffold(
      floatingActionButton: _selectionMode
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 84),
              // v3.4 契约 §2.5：FAB 分裂成「新建 / 扫描」。
              //
              // 不用两个叠起来的 extended FAB（手机上会盖住列表底行），
              // 而是「扫描」小圆 + 「新建」小圆并排：两者都是一次性动作，
              // 平级的两个圆比主次按钮更好点，也不会互相挡。
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton(
                    heroTag: 'scan',
                    tooltip: '扫描文字',
                    mini: true,
                    onPressed: () => context.push('/scan'),
                    backgroundColor: t.colors.surface,
                    foregroundColor: t.colors.accentStrong,
                    child: const Icon(Icons.document_scanner_outlined, size: 20),
                  ),
                  const SizedBox(width: 10),
                  FloatingActionButton.extended(
                    heroTag: 'newCard',
                    onPressed: () => context.push('/editor'),
                    backgroundColor: t.colors.accent,
                    foregroundColor: t.colors.onAccent,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text(AppStrings.newCard),
                  ),
                ],
              ),
            ),
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_selectionMode)
                  _SelectionBar(
                    count: _selectedCardIds.length,
                    onAskAi: _askAiWithSelection,
                    onClose: _exitSelection,
                    onSelectAll: () {
                      final cards = _lastCards;
                      setState(() {
                        if (_selectedCardIds.length == cards.length) {
                          _selectedCardIds.clear();
                          _selectionMode = false;
                        } else {
                          _selectedCardIds
                            ..clear()
                            ..addAll(cards.map((c) => c.id));
                        }
                      });
                    },
                  )
                else
                  _LibraryHeader(
                    starredOnly: _starredOnly,
                    onToggleStarredOnly: () {
                      setState(() => _starredOnly = !_starredOnly);
                      _reload();
                    },
                    // 契约 §2.14：顶栏显示当前路径（父显示「（全部）」+ 子科目数）。
                    deckName: deck == null
                        ? '未选择科目'
                        : _libraryDeckSubtitle(ref.read(deckTreeProvider), deck),
                    mode: _mode,
                    onToggleMode: () => setState(() {
                      _mode = _mode == _ViewMode.list
                          ? _ViewMode.grid
                          : _ViewMode.list;
                    }),
                    actions: [
                      _IconAction(
                        action: _LibraryAction.tags,
                        onTap: _runAction,
                      ),
                      _IconAction(
                        action: _LibraryAction.stats,
                        onTap: _runAction,
                      ),
                      _IconAction(
                        action: _LibraryAction.decks,
                        onTap: _runAction,
                      ),
                      _IconAction(
                        action: _LibraryAction.import,
                        onTap: _runAction,
                      ),
                      _IconAction(
                        action: _LibraryAction.trash,
                        onTap: _runAction,
                      ),
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: AppStrings.searchHint,
                      prefixIcon: Icon(Icons.search, size: 18),
                    ),
                    onChanged: (value) {
                      _query = value;
                      _reload();
                    },
                  ),
                ),
                Expanded(
                  child: FutureBuilder<_LibraryData>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final data = snapshot.data!;
                      _lastCards = data.cards;
                      return _body(t, data);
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

  List<CardItem> _lastCards = const [];

  /// 卡库顶栏副行：选中父科目时写清「这一屏含哪些子科目」。
  ///
  /// 不写的话，选了「日语 N2」看到 30 张卡，用户没法从界面上知道
  /// 这 30 张里有子科目的——那和「科目页说有 30 张」对不上就是他来问的问题。
  String _libraryDeckSubtitle(DeckTree tree, Deck deck) {
    final childCount = tree.childCount(deck.id);
    if (deck.parentId == null) {
      return childCount == 0
          ? '${deck.name}（全部）'
          : '${deck.name}（全部）· 含 $childCount 个子科目';
    }
    return deckScopeLabel(tree, deck.id);
  }

  Widget _body(PaperTheme t, _LibraryData data) {
    final header = <Widget>[
      if (data.tags.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in data.tags)
                PaperPill(
                  label: tag,
                  selected: _selectedTags.contains(tag),
                  onTap: () => _toggleTag(tag),
                ),
              if (_selectedTags.isNotEmpty)
                PaperPill(
                  label: '清除筛选',
                  icon: Icons.close,
                  onTap: () {
                    _selectedTags.clear();
                    _reload();
                  },
                ),
            ],
          ),
        ),
      PaperCard(
        child: Row(
          children: [
            Expanded(
              child: StatBlock(value: '${data.stats.total}', label: '总卡片'),
            ),
            Expanded(
              child: StatBlock(
                value: '${data.stats.due}',
                label: '今天到期',
                color: t.colors.accentStrong,
              ),
            ),
            Expanded(
              child: StatBlock(value: '${data.stats.newCards}', label: '新卡'),
            ),
            Expanded(
              child: StatBlock(value: '${data.stats.learning}', label: '学习中'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
    ];

    if (data.cards.isEmpty) {
      return ListView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, navContentBottomInset(context)),
        children: [
          ...header,
          EmptyState(
            icon: Icons.auto_stories_outlined,
            title: AppStrings.emptyLibrary,
            hint: _selectedTags.isEmpty
                ? AppStrings.emptyLibraryHint
                : '没有同时带有这些标签的卡片。',
            action: FilledButton(
              onPressed: () => context.push('/editor'),
              child: const Text(AppStrings.newCard),
            ),
          ),
        ],
      );
    }

    if (_mode == _ViewMode.grid) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // 这里的 maxWidth 是「扣掉侧栏与两侧留白之后」的可用宽，不是屏幕宽：
          // 侧栏 220 + 正文上限 840，所以 1024dp 屏幕到这里只剩 ~840。
          // 4 列只能按可用宽判定，否则 1024dp 档永远进不到 4 列。
          final columns = constraints.maxWidth >= 780
              ? 4
              : (constraints.maxWidth >= 560 ? 3 : 2);
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                sliver: SliverList(delegate: SliverChildListDelegate(header)),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, navContentBottomInset(context)),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.92,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final card = data.cards[index];
                    return _GridTile(
                      card: card,
                      selected: _selectedCardIds.contains(card.id),
                      selectionMode: _selectionMode,
                      store: ref.read(mediaStoreProvider),
                      onTap: () => _selectionMode
                          ? _toggleSelection(card.id)
                          : context.push('/card/${card.id}'),
                      onLongPress: () => _enterSelection(card.id),
                    );
                  }, childCount: data.cards.length),
                ),
              ),
            ],
          );
        },
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
      itemCount: data.cards.length + header.length,
      itemBuilder: (context, index) {
        if (index < header.length) return header[index];
        final card = data.cards[index - header.length];
        // 契约 §7.8：右滑加标签/埋到明天，左滑删除/移动；阈值 148，>40 吸附。
        return _SwipeableCard(
          key: ValueKey(card.id),
          card: card,
          selected: _selectedCardIds.contains(card.id),
          selectionMode: _selectionMode,
          onTap: () => _selectionMode
              ? _toggleSelection(card.id)
              : context.push('/card/${card.id}'),
          onLongPress: () => _enterSelection(card.id),
          onAction: (action) => _handleCardAction(card, action),
          trailing: const SizedBox(height: 10),
          store: ref.read(mediaStoreProvider),
        );
      },
    );
  }

  Future<void> _handleCardAction(CardItem card, _CardAction action) async {
    switch (action) {
      case _CardAction.addTag:
        final tag = await _pickTag();
        if (tag == null) return;
        await ref
            .read(tagRepositoryProvider)
            .addTagToNote(noteId: card.noteId, tag: tag);
        ref.read(dataRevisionProvider.notifier).bump();
      case _CardAction.buryTomorrow:
        await ref.read(cardRepositoryProvider).buryNote(noteId: card.noteId);
        ref.read(dataRevisionProvider.notifier).bump();
        _toast('已埋到明天');
      case _CardAction.askAi:
        await _askAi([card.id]);
      case _CardAction.delete:
        await ref.read(cardRepositoryProvider).softDeleteCard(card.id);
        ref.read(dataRevisionProvider.notifier).bump();
        _toast('已移入回收站');
      case _CardAction.move:
        final deckId = await _pickDeck();
        if (deckId == null) return;
        await ref
            .read(cardRepositoryProvider)
            .moveNote(noteId: card.noteId, newDeckId: deckId);
        ref.read(dataRevisionProvider.notifier).bump();
        _toast('已移动');
    }
  }

  /// 关闭多选，把卡片带进 AI 会话（契约 §2.4 AI 区）。
  Future<void> _askAiWithSelection() async {
    await _askAi(_selectedCardIds.toList());
  }

  Future<void> _askAi(List<int> cardIds) async {
    if (cardIds.isEmpty) return;
    final ask = await _pickAskKind(cardIds.length);
    if (ask == null || !mounted) return;
    if (_selectionMode) setState(_exitSelection);
    await startAiSessionWithCards(context, ref, cardIds: cardIds, ask: ask);
  }

  Future<AiAskKind?> _pickAskKind(int count) {
    final t = PaperTheme.of(context);
    return showModalBottomSheet<AiAskKind>(
      context: context,
      backgroundColor: t.colors.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '带 $count 张卡去问 AI',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final kind in AiAskKind.values)
              ListTile(
                dense: true,
                leading: const Icon(Icons.auto_awesome_outlined, size: 18),
                title: Text(kind.label, style: const TextStyle(fontSize: 13)),
                // 提示词可能被用户改过，从 PromptStore 读；没改过时就是默认。
                subtitle: FutureBuilder<String>(
                  future: ref.read(promptStoreProvider).load(kind.promptId),
                  builder: (context, snapshot) => Text(
                    snapshot.data ?? kind.defaultPrompt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: t.colors.hint),
                  ),
                ),
                onTap: () => Navigator.pop(context, kind),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<String?> _pickTag() {
    // controller 必须由对话框自己持有：在 showDialog 返回后立刻 dispose，
    // 会在退场动画期间触发 TextField 的 "_dependents.isEmpty" 断言（真机红屏）。
    return showDialog<String>(
      context: context,
      builder: (context) => const _TagDialog(),
    );
  }

  Future<int?> _pickDeck() async {
    final tree = ref.read(deckTreeProvider);
    if (tree.decks.length < 2) {
      _toast('只有一个科目，无需移动');
      return null;
    }
    // 移动目标可以是父也可以是子（子科目也能独立装卡）。
    final picked = await showDeckTreePicker(
      context,
      tree: tree,
      title: '移动到科目',
      searchHint: '搜索目标科目',
    );
    return picked?.deckId;
  }
}

enum _CardAction { addTag, buryTomorrow, askAi, delete, move }

/// 卡库顶栏：标题独占一行，6 个操作单独一行（手机 3×2 的排布由 Wrap 自然换行）。
class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.deckName,
    required this.mode,
    required this.onToggleMode,
    required this.actions,
    required this.starredOnly,
    required this.onToggleStarredOnly,
  });

  final String deckName;
  final _ViewMode mode;
  final VoidCallback onToggleMode;
  final List<Widget> actions;

  /// 当前是否「只看收藏」。
  final bool starredOnly;

  /// 切换「只看收藏」。
  final VoidCallback onToggleStarredOnly;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // v3.8 用户口径：「卡库」文字右边、整行右对齐放一颗星星，
          // 点它只看收藏的卡片，再点回全部。
          // 星星跟标题同一行（不在图标条里），因为它筛的是「内容」不是「工具」。
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                AppStrings.libraryTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Spacer(),
              _StarFilterButton(
                active: starredOnly,
                onTap: onToggleStarredOnly,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            deckName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: t.colors.hint),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 2,
            runSpacing: 2,
            children: [
              ...actions,
              IconButton(
                tooltip: mode == _ViewMode.list ? '切换为网格' : '切换为列表',
                onPressed: onToggleMode,
                icon: Icon(
                  mode == _ViewMode.list
                      ? Icons.grid_view_outlined
                      : Icons.view_list_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({required this.action, required this.onTap});

  final _LibraryAction action;
  final void Function(_LibraryAction) onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: action.label,
      onPressed: () => onTap(action),
      icon: Icon(action.icon),
    );
  }
}

/// 「只看收藏」的星星按钮（v3.8 契约 §2.16）。
///
/// 与图标条里的那排工具区分开：它是**筛选状态**，所以选中时实心 + 浅底，
/// 未选中时只有一个描边星星。点击区 40×40，比纯 24dp 图标好点。
class _StarFilterButton extends StatelessWidget {
  const _StarFilterButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Semantics(
      button: true,
      toggled: active,
      label: active ? '显示全部卡片' : '只看收藏的卡片',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: active ? t.colors.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  active ? Icons.star : Icons.star_border,
                  size: 20,
                  color: active ? t.colors.accentStrong : t.colors.text3,
                ),
                const SizedBox(width: 4),
                Text(
                  active ? '收藏中' : '只看收藏',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active ? t.colors.accentStrong : t.colors.hint,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.onClose,
    required this.onSelectAll,
    required this.onAskAi,
  });

  final int count;
  final VoidCallback onClose;
  final VoidCallback onSelectAll;

  /// 把选中的卡带进 AI 会话（契约 §2.4 AI 区）。
  final VoidCallback onAskAi;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: t.colors.accentSoft,
        border: Border(bottom: BorderSide(color: t.colors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '退出多选',
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 20),
          ),
          Expanded(
            child: Text(
              '已选择 $count 张',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: t.colors.accentStrong,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onAskAi,
            icon: const Icon(Icons.auto_awesome_outlined, size: 16),
            label: const Text('问 AI'),
          ),
          TextButton(onPressed: onSelectAll, child: const Text('全选')),
        ],
      ),
    );
  }
}

/// 滑动卡片：左侧（右滑露出）加标签/埋到明天；右侧（左滑露出）删除/移动。
///
/// 契约 §7.8：露出 148，位移 >40 吸附全开，否则回弹。
class _SwipeableCard extends StatefulWidget {
  const _SwipeableCard({
    super.key,
    required this.card,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.onAction,
    required this.trailing,
    required this.store,
  });

  final MediaStore store;
  final CardItem card;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final void Function(_CardAction) onAction;
  final Widget trailing;

  @override
  State<_SwipeableCard> createState() => _SwipeableCardState();
}

class _SwipeableCardState extends State<_SwipeableCard> {
  static const double _reveal = 148;
  static const double _snap = 40;

  double _offset = 0;

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _offset = (_offset + details.delta.dx).clamp(-_reveal, _reveal);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    setState(() {
      if (_offset.abs() > _snap) {
        _offset = _offset > 0 ? _reveal : -_reveal;
      } else {
        _offset = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // 多选模式下不做滑动（避免与点选冲突）。
    if (widget.selectionMode) {
      return _plain();
    }
    // 动作层始终在树里（手势/布局稳定），但完全透明时不绘制。
    // 裁剪只包住卡片本体：间距放在裁剪之外，否则色块会伸进卡片下沿的留白。
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(t.radii.lg),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: _offset == 0,
                  child: Opacity(
                    opacity: _offset == 0 ? 0 : 1,
                    child: Row(
                      children: [
                        // 右滑露出的两个动作在左。
                        _SwipeAction(
                          width: _reveal / 2,
                          color: t.colors.accentSoft,
                          fg: t.colors.accentStrong,
                          icon: Icons.sell_outlined,
                          label: '加标签',
                          onTap: () {
                            widget.onAction(_CardAction.addTag);
                            setState(() => _offset = 0);
                          },
                        ),
                        _SwipeAction(
                          width: _reveal / 2,
                          color: t.colors.surface2,
                          fg: t.colors.text2,
                          icon: Icons.bedtime_outlined,
                          label: '明天',
                          onTap: () {
                            widget.onAction(_CardAction.buryTomorrow);
                            setState(() => _offset = 0);
                          },
                        ),
                        const Spacer(),
                        // 左滑露出：问 AI / 删除 / 移动（三个各 148/3，避免挤压）。
                        _SwipeAction(
                          width: _reveal / 3,
                          color: t.colors.surface2,
                          fg: t.colors.accentStrong,
                          icon: Icons.auto_awesome_outlined,
                          label: '问AI',
                          onTap: () {
                            widget.onAction(_CardAction.askAi);
                            setState(() => _offset = 0);
                          },
                        ),
                        _SwipeAction(
                          width: _reveal / 3,
                          color: t.colors.danger.withValues(alpha: 0.12),
                          fg: t.colors.danger,
                          icon: Icons.delete_outline,
                          label: '删除',
                          onTap: () {
                            widget.onAction(_CardAction.delete);
                            setState(() => _offset = 0);
                          },
                        ),
                        _SwipeAction(
                          width: _reveal / 3,
                          color: t.colors.surface2,
                          fg: t.colors.text2,
                          icon: Icons.drive_file_move_outlined,
                          label: '移动',
                          onTap: () {
                            widget.onAction(_CardAction.move);
                            setState(() => _offset = 0);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(_offset, 0),
                child: GestureDetector(
                  onHorizontalDragUpdate: _onDragUpdate,
                  onHorizontalDragEnd: _onDragEnd,
                  child: _tile(),
                ),
              ),
            ],
          ),
        ),
        widget.trailing,
      ],
    );
  }

  Widget _tile() {
    return _CardTile(
      card: widget.card,
      selected: widget.selected,
      selectionMode: widget.selectionMode,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      store: widget.store,
    );
  }

  /// 无滑动（多选模式）时：卡片 + 间距。多选下也不漏色块，所以不需要裁剪层。
  Widget _plain() {
    return Column(children: [_tile(), widget.trailing]);
  }
}

/// 「加标签」对话框：自己持有 TextEditingController，随 State 一起销毁。
class _TagDialog extends StatefulWidget {
  const _TagDialog();

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _controller.text.trim();
    Navigator.pop(context, v.isEmpty ? null : v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('加标签'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(hintText: '标签名'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(onPressed: _submit, child: const Text(AppStrings.confirm)),
      ],
    );
  }
}

class _SwipeAction extends StatelessWidget {
  const _SwipeAction({
    required this.width,
    required this.color,
    required this.fg,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final double width;
  final Color color;
  final Color fg;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            color: color,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: fg),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(fontSize: 11, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.card,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.store,
  });

  final MediaStore store;
  final CardItem card;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return GestureDetector(
      onLongPress: onLongPress,
      child: PaperCard(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        color: selected ? t.colors.accentSoft : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (selectionMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      size: 18,
                      color: selected ? t.colors.accentStrong : t.colors.text3,
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: card.state.isNew
                        ? t.colors.accentSoft
                        : t.colors.surface2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    card.state.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: card.state.isNew
                          ? t.colors.accentStrong
                          : t.colors.text3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  relativeDayLabel(card.due, DateTime.now()),
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
                const Spacer(),
                if (card.tags.isNotEmpty)
                  Text(
                    card.tags.take(2).join(' · '),
                    style: TextStyle(fontSize: 11, color: t.colors.hint),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // 契约 §2.10：列表只显示第一个文本字段；有图时右侧 44×44 缩略图。
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.front,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.back,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.6,
                          color: t.colors.text3,
                        ),
                      ),
                    ],
                  ),
                ),
                if (card.firstImageValue != null) ...[
                  const SizedBox(width: 10),
                  MediaImage(
                    value: card.firstImageValue!,
                    store: store,
                    semanticsLabel: '封面图',
                    thumbnail: true,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GridTile extends StatelessWidget {
  const _GridTile({
    required this.card,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.store,
  });

  final MediaStore store;
  final CardItem card;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return GestureDetector(
      onLongPress: onLongPress,
      child: PaperCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        color: selected ? t.colors.accentSoft : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (selectionMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      size: 16,
                      color: selected ? t.colors.accentStrong : t.colors.text3,
                    ),
                  ),
                Expanded(
                  child: Text(
                    card.state.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: card.state.isNew
                          ? t.colors.accentStrong
                          : t.colors.text3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Text(
                card.front,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              relativeDayLabel(card.due, DateTime.now()),
              style: TextStyle(fontSize: 10, color: t.colors.hint),
            ),
          ],
        ),
      ),
    );
  }
}
