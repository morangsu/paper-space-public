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

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  String _query = '';
  Future<({List<CardItem> cards, CardStats stats})>? _future;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  void _reload() {
    final deck = ref.read(currentDeckProvider);
    setState(() {
      _future = deck == null
          ? Future.value((cards: <CardItem>[], stats: const CardStats(total: 0, due: 0, newCards: 0, learning: 0)))
          : _load(deck);
    });
  }

  Future<({List<CardItem> cards, CardStats stats})> _load(Deck deck) async {
    final repo = ref.read(cardRepositoryProvider);
    final cards = await repo.listCards(deckId: deck.id, query: _query);
    final stats = await repo.stats(deckId: deck.id, now: DateTime.now().toUtc());
    return (cards: cards, stats: stats);
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/editor'),
        backgroundColor: t.colors.accent,
        foregroundColor: t.colors.onAccent,
        icon: const Icon(Icons.add, size: 18),
        label: const Text(AppStrings.newCard),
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
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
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
                  child: FutureBuilder<({List<CardItem> cards, CardStats stats})>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final data = snapshot.data!;
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
                        children: [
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
                              hint: AppStrings.emptyLibraryHint,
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
