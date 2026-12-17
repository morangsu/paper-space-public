import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'review_repository.dart';

/// 「再学几张新卡」可选的数量（v3.8）。
///
/// 给 5/10/20 三档而不是自由输入：复习结束页是个「顺手再加一点」的场景，
/// 弹个数字键盘反而拦路。20 是契约 §5.4 的默认每日新卡上限。
const List<int> _kExtraNewOptions = [5, 10, 20];

class SessionPage extends ConsumerStatefulWidget {
  const SessionPage({super.key});

  @override
  ConsumerState<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends ConsumerState<SessionPage> {
  /// 弹「再学几张」并把它记成一次性加量，然后进复习页。
  ///
  /// 额度不在这里校验：能不能真的取到卡，由 startSession 按当时的
  /// 新卡库存 + 复习总闸算。这里只负责把「想再多学几张」这件事传下去。
  Future<void> _learnExtraNew() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(
              '再学几张新卡？',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                '这会临时放宽今天的「每日新卡上限」，'
                '但不会突破「每日复习上限」。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: PaperTheme.of(sheetContext).colors.hint,
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final count in _kExtraNewOptions)
              ListTile(
                title: Text('$count 张'),
                onTap: () => Navigator.pop(sheetContext, count),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null) return;
    ref.read(extraNewRequestProvider.notifier).request(picked);
    if (!mounted) return;
    context.go('/review');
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
                        OutlinedButton.icon(
                          onPressed: () => context.push('/practice'),
                          icon: const Icon(Icons.quiz_outlined, size: 18),
                          label: const Text('去刷题'),
                        ),
                        const SizedBox(height: 8),
                        // v3.8：今天的新卡额度用完之后，仍然可以主动加学。
                        //
                        // 只放宽「每日新卡上限」，不放宽「每日复习总闸」——
                        // 一天之内想多学几张新卡是合理需求，把总闸也放宽就成了
                        // 「一键无限刷」，那会毁掉 FSRS 需要的间隔。
                        OutlinedButton.icon(
                          onPressed: _learnExtraNew,
                          icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                          label: const Text('再学几张新卡'),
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
