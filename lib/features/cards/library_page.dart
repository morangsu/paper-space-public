import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../decks/models.dart';
import 'models.dart';

typedef _LibraryData = ({List<CardItem> cards, CardStats stats, List<String> tags});

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  String _query = '';
  final Set<String> _selectedTags = {};
  Future<_LibraryData>? _future;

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
              stats: const CardStats(total: 0, due: 0, newCards: 0, learning: 0),
              tags: <String>[],
            ))
          : _load(deck);
    });
  }

  Future<_LibraryData> _load(Deck deck) async {
    final repo = ref.read(cardRepositoryProvider);
    final cards = await repo.listCards(
      deckId: deck.id,
      query: _query,
      tags: _selectedTags.toList(),
    );
    final stats = await repo.stats(deckId: deck.id, now: DateTime.now().toUtc());
    final tags = await repo.availableTags(deck.id);
    return (cards: cards, stats: stats, tags: tags);
  }

  void _toggleTag(String tag) {
    if (_selectedTags.contains(tag)) {
      _selectedTags.remove(tag);
    } else {
      _selectedTags.add(tag);
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // 编辑/导入/恢复/回收站等写操作会 bump，长驻的卡库据此重新取数。
    ref.listen(dataRevisionProvider, (_, _) => _reload());
    // 切换科目也要重新取数：卡库是 shell tab，保活时不会重跑 initState。
    ref.listen(currentDeckProvider, (previous, next) {
      if (previous?.id == next?.id) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    });
    final deck = ref.watch(currentDeckProvider);
    return Scaffold(
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: FloatingActionButton.extended(
          onPressed: () => context.push('/editor'),
          backgroundColor: t.colors.accent,
          foregroundColor: t.colors.onAccent,
          icon: const Icon(Icons.add, size: 18),
          label: const Text(AppStrings.newCard),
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
                PageHeader(
                  title: AppStrings.libraryTitle,
                  subtitle: deck?.name ?? '未选择科目',
                  actions: [
                    IconButton(
                      tooltip: AppStrings.tagsTitle,
                      onPressed: () => context.push('/tags'),
                      icon: const Icon(Icons.sell_outlined),
                    ),
                    IconButton(
                      tooltip: AppStrings.statsTitle,
                      onPressed: () => context.push('/stats'),
                      icon: const Icon(Icons.bar_chart),
                    ),
                    IconButton(
                      tooltip: '回收站',
                      onPressed: () => context.push('/trash'),
                      icon: const Icon(Icons.delete_outline),
                    ),
                    IconButton(
                      tooltip: AppStrings.importTitle,
                      onPressed: () => context.push('/import'),
                      icon: const Icon(Icons.file_download_outlined),
                    ),
                    IconButton(
                      tooltip: AppStrings.decksTitle,
                      onPressed: () => context.push('/decks'),
                      icon: const Icon(Icons.tune),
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
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                        children: [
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
                                Expanded(child: StatBlock(value: '${data.stats.total}', label: '总卡片')),
                                Expanded(child: StatBlock(value: '${data.stats.due}', label: '今天到期', color: t.colors.accentStrong)),
                                Expanded(child: StatBlock(value: '${data.stats.newCards}', label: '新卡')),
                                Expanded(child: StatBlock(value: '${data.stats.learning}', label: '学习中')),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (data.cards.isEmpty)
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
                            )
                          else
                            for (final card in data.cards) ...[
                              _CardTile(card: card, onTap: () => context.push('/card/${card.id}')),
                              const SizedBox(height: 10),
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

class _CardTile extends StatelessWidget {
  const _CardTile({required this.card, required this.onTap});

  final CardItem card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return PaperCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: card.state.isNew ? t.colors.accentSoft : t.colors.surface2,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  card.state.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: card.state.isNew ? t.colors.accentStrong : t.colors.text3,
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
                Text(card.tags.take(2).join(' · '), style: TextStyle(fontSize: 11, color: t.colors.hint)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            card.front,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, height: 1.6, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            card.back,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text3),
          ),
        ],
      ),
    );
  }
}
