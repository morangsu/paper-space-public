import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'review_repository.dart';

class SessionPage extends ConsumerWidget {
  const SessionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: PaperCard(
                    padding: const EdgeInsets.all(28),
                    elevated: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(Icons.spa_outlined, size: 40, color: t.colors.accentStrong),
                        const SizedBox(height: 16),
                        Text('这一轮结束了', style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 8),
                        Text(
                          deck == null
                              ? '选择一个科目再开始吧。'
                              : '科目「${deck.name}」的名额已经归还，随时可以继续。',
                          style: TextStyle(fontSize: 13, height: 1.7, color: t.colors.hint),
                        ),
                        const SizedBox(height: 24),
                        FutureBuilder<DailyQuota>(
                          future: deck == null
                              ? Future.value(const DailyQuota(
                                  reviewCount: 0,
                                  newCount: 0,
                                  reservedReview: 0,
                                  reservedNew: 0,
                                  reviewPerDay: 200,
                                  newPerDay: 20,
                                ))
                              : ref
                                  .read(reviewRepositoryProvider)
                                  .quota(
                                    deckId: deck.id,
                                    now: DateTime.now().toUtc(),
                                    // v3.3：今日进度按「当前节点 + 其子科目」算。
                                    scopeIds: ref.read(cardScopeIdsProvider),
                                  ),
                          builder: (context, snapshot) {
                            final quota = snapshot.data;
                            return Row(
                              children: [
                                Expanded(
                                  child: StatBlock(
                                    value: '${quota?.reviewCount ?? 0}',
                                    label: '今日已复习',
                                  ),
                                ),
                                Expanded(
                                  child: StatBlock(
                                    value: '${quota?.newCount ?? 0}',
                                    label: '今日新卡',
                                    color: t.colors.accentStrong,
                                  ),
                                ),
                                Expanded(
                                  child: StatBlock(
                                    value: '${quota?.reviewRemaining ?? 0}',
                                    label: '今日剩余',
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 28),
                        FilledButton(
                          onPressed: () => context.go('/review'),
                          child: const Text('继续复习'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => context.go('/library'),
                          child: const Text('回到卡库'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
