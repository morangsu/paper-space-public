import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/models.dart';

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
    // v3.3：父科目的详情统计要含子科目，否则「科目页说有 30 张、
    // 点进去只有 12 张」这种对不上就会出现。
    final scope = ref.read(deckTreeProvider).subtreeIds(widget.deckId);
    final stats = await ref
        .read(cardRepositoryProvider)
        .stats(
          deckId: widget.deckId,
          deckIds: scope,
          now: DateTime.now().toUtc(),
        );
    if (!mounted) return;
    setState(() => _stats = stats);
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final tree = ref.watch(deckTreeProvider);
    final deck = tree.byId(widget.deckId);
    if (deck == null) {
      return const Scaffold(body: EmptyState(title: '科目不存在'));
    }
    final children = tree.childrenOf(deck.id);
    final parent = tree.byId(deck.parentId);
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
                  // 契约 §2.14：顶栏显示当前路径（父「X（全部）」/ 子「X › Y」）。
                  subtitle: deck.parentId == null
                      ? (children.isEmpty
                            ? AppStrings.deckDetail
                            : '${AppStrings.deckDetail} · 含 ${children.length} 个子科目')
                      : '${parent?.name ?? '科目'} › ${deck.name}',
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
