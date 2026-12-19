import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_shell.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../review/review_repository.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: ContentWidth(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  navContentBottomInset(context),
                ),
                children: [
                  Text(
                    AppStrings.settingsTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    deck == null ? '还没有科目' : '当前科目：${deck.name}',
                    style: TextStyle(fontSize: 13, color: t.colors.hint),
                  ),
                  const SizedBox(height: 20),
                  PaperCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _Tile(
                          icon: Icons.menu_book_outlined,
                          title: AppStrings.decksTitle,
                          onTap: () => context.push('/decks'),
                        ),
                        _Tile(
                          icon: Icons.school_outlined,
                          title: '刷题',
                          onTap: () => context.push('/practice'),
                        ),
                        _Tile(
                          icon: Icons.auto_awesome_outlined,
                          title: 'AI',
                          onTap: () => context.push('/settings/ai'),
                        ),
                        _Tile(
                          icon: Icons.speed_outlined,
                          title: AppStrings.scheduler,
                          onTap: () => context.push('/settings/scheduler'),
                        ),
                        _Tile(
                          icon: Icons.palette_outlined,
                          title: AppStrings.appearance,
                          onTap: () => context.push('/settings/appearance'),
                        ),
                        _Tile(
                          icon: Icons.notifications_none,
                          title: '复习提醒',
                          onTap: () => context.push('/settings/reminder'),
                        ),
                        _Tile(
                          icon: Icons.record_voice_over_outlined,
                          title: '朗读与听写',
                          onTap: () => context.push('/settings/tts'),
                        ),
                        _Tile(
                          icon: Icons.accessibility_new_outlined,
                          title: AppStrings.a11y,
                          onTap: () => context.push('/settings/a11y'),
                        ),
                        _Tile(
                          icon: Icons.lock_outline,
                          title: AppStrings.data,
                          onTap: () => context.push('/settings/data'),
                        ),
                        _Tile(
                          icon: Icons.sync_outlined,
                          title: AppStrings.syncTitle,
                          onTap: () => context.push('/sync'),
                        ),
                        _Tile(
                          icon: Icons.info_outline,
                          title: AppStrings.about,
                          onTap: () => context.push('/settings/about'),
                          last: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (deck != null)
                    _QuotaCard(deckId: deck.id)
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuotaCard extends ConsumerWidget {
  const _QuotaCard({required this.deckId});

  final int deckId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    return PaperCard(
      child: FutureBuilder<DailyQuota>(
        future: ref
            .read(reviewRepositoryProvider)
            .quota(
              deckId: deckId,
              now: DateTime.now().toUtc(),
              scopeIds: ref.read(cardScopeIdsProvider),
            ),
        builder: (context, snapshot) {
          final quota = snapshot.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('今日进度', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      value:
                          '${quota?.reviewCount ?? 0} / ${quota?.reviewPerDay ?? 200}',
                      label: '已复习 / 上限',
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value:
                          '${quota?.newCount ?? 0} / ${quota?.newPerDay ?? 20}',
                      label: '新卡 / 上限',
                      color: t.colors.accentStrong,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Column(
      children: [
        ListTile(
          leading: Icon(icon, size: 20, color: t.colors.text3),
          title: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          trailing: Icon(Icons.chevron_right, size: 18, color: t.colors.hint),
          onTap: onTap,
        ),
        if (!last) Divider(height: 1, indent: 56, color: t.colors.border),
      ],
    );
  }
}
