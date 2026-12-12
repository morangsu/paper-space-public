import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/models.dart';
import 'models.dart';

class DeckDetailPage extends ConsumerStatefulWidget {
  const DeckDetailPage({super.key, required this.deckId});

  final int deckId;

  @override
  ConsumerState<DeckDetailPage> createState() => _DeckDetailPageState();
}

class _DeckDetailPageState extends ConsumerState<DeckDetailPage> {
  CardStats? _stats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final stats = await ref
        .read(cardRepositoryProvider)
        .stats(deckId: widget.deckId, now: DateTime.now().toUtc());
    if (!mounted) return;
    setState(() => _stats = stats);
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
    final deck = decks.where((d) => d.id == widget.deckId).firstOrNull;
    if (deck == null) {
      return const Scaffold(body: EmptyState(title: '科目不存在'));
    }
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: deck.name,
                  subtitle: AppStrings.deckDetail,
                  showBack: true,
                  actions: [
                    IconButton(
                      tooltip: AppStrings.deckSettings,
                      onPressed: () async {
                        await context.push('/deck/${deck.id}/settings');
                        if (mounted) _load();
                      },
                      icon: const Icon(Icons.tune),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    padding: contentPadding(context, bottom: 32),
                    children: [
                      PaperCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: StatBlock(
                                value: '${_stats?.total ?? 0}',
                                label: '总卡片',
                              ),
                            ),
                            Expanded(
                              child: StatBlock(
                                value: '${_stats?.due ?? 0}',
                                label: '今天到期',
                                color: t.colors.accentStrong,
                              ),
                            ),
                            Expanded(
                              child: StatBlock(
                                value: '${_stats?.newCards ?? 0}',
                                label: '新卡',
                              ),
                            ),
                            Expanded(
                              child: StatBlock(
                                value: '${_stats?.learning ?? 0}',
                                label: '学习中',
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
                              '学习参数',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            _kv(
                              '目标记忆率',
                              '${(deck.config.desiredRetention * 100).round()}%',
                            ),
                            _kv('每日新卡上限', '${deck.config.newPerDay}'),
                            _kv('每日复习上限', '${deck.config.reviewPerDay}'),
                            _kv('单次会话上限', '${deck.config.sessionCap}'),
                            _kv(
                              '学习步骤',
                              '${deck.config.learningStepsMin.join(' / ')} 分钟',
                            ),
                            _kv(
                              '重学步骤',
                              '${deck.config.relearnStepsMin.join(' / ')} 分钟',
                            ),
                            _kv('FSRS 版本', deck.config.fsrsVersion),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context.push('/import'),
                              icon: const Icon(
                                Icons.file_download_outlined,
                                size: 18,
                              ),
                              label: const Text(AppStrings.importAction),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () async {
                                await ref
                                    .read(settingsProvider.notifier)
                                    .selectDeck(deck.id);
                                if (!context.mounted) return;
                                context.go('/review');
                              },
                              icon: const Icon(
                                Icons.play_arrow_outlined,
                                size: 18,
                              ),
                              label: const Text('开始复习'),
                            ),
                          ),
                        ],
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

  Widget _kv(String label, String value) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
