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
import 'package:paper_space/core/widgets/native_text_field.dart';

part 'library_page_widgets.dart';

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
                  child: NativeTextField(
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
