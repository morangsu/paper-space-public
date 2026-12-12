import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

class DecksPage extends ConsumerWidget {
  const DecksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    final decks = ref.watch(decksProvider);
    final current = ref.watch(currentDeckProvider);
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
                      onPressed: () => _create(context, ref),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                Expanded(
                  child: decks.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('加载失败：$e')),
                    data: (list) => list.isEmpty
                        ? EmptyState(
                            icon: Icons.menu_book_outlined,
                            title: '还没有科目',
                            hint: '一个科目就是一个 Deck，卡片都装在科目里。',
                            action: FilledButton(
                              onPressed: () => _create(context, ref),
                              child: const Text(AppStrings.newDeck),
                            ),
                          )
                        : ListView(
                            padding: contentPadding(context, bottom: 32),
                            children: [
                              for (final deck in list) ...[
                                PaperCard(
                                  onTap: () => context.push('/deck/${deck.id}'),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: t.colors.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.menu_book_outlined,
                                          size: 18,
                                          color: t.colors.accentStrong,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              deck.name,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '每日新卡 ${deck.config.newPerDay} · 复习 ${deck.config.reviewPerDay} · 记忆率 ${(deck.config.desiredRetention * 100).round()}%',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: t.colors.hint,
                                              ),
                                            ),
                                            if (deck.configProblems.isNotEmpty)
                                              Text(
                                                '配置已回退默认值：${deck.configProblems.join('；')}',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: t.colors.warning,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (current?.id == deck.id)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: t.colors.accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            '当前',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: t.colors.accentStrong,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(AppStrings.newDeck),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: AppStrings.deckName),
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
    final deck = await ref.read(decksProvider.notifier).create(name);
    await ref.read(settingsProvider.notifier).selectDeck(deck.id);
  }
}
