import 'package:go_router/go_router.dart';

import '../features/cards/card_detail_page.dart';
import '../features/cards/card_history_page.dart';
import '../features/cards/editor_page.dart';
import '../features/cards/library_page.dart';
import '../features/decks/deck_detail_page.dart';
import '../features/decks/deck_settings_page.dart';
import '../features/decks/decks_page.dart';
import '../core/onboarding_gate.dart';
import '../features/error/error_page.dart';
import '../features/import/import_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/review/review_page.dart';
import '../features/review/session_page.dart';
import '../features/settings/settings_detail_pages.dart';
import '../features/settings/settings_page.dart';
import '../features/stats/stats_page.dart';
import '../features/sync/sync_page.dart';
import '../features/tags/tags_page.dart';
import '../features/trash/trash_page.dart';
import 'app_shell.dart';

/// 22 条上线路由：14 条来自 design/handoff/flutter-mapping.md §4，
/// 外加 /import、/trash（M1b）、/stats（附录 C）、/card/:id/history（附录 D）、
/// /tags（附录 F）、/onboarding（附录 G）、/error（附录 H）与 /sync（附录 I）。
final appRouter = GoRouter(
  initialLocation: '/review',
  // 首启引导门（附录 G）：main 依 app_settings.onboarding_done 设置，完成后置 false。
  redirect: (context, state) {
    if (onboardingRequired && state.matchedLocation != '/onboarding') {
      return '/onboarding';
    }
    return null;
  },
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/review', builder: (context, state) => const ReviewPage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/library', builder: (context, state) => const LibraryPage())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/editor',
              builder: (context, state) => EditorPage(
                cardId: int.tryParse(state.uri.queryParameters['cardId'] ?? ''),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/settings', builder: (context, state) => const SettingsPage())],
        ),
      ],
    ),
    GoRoute(path: '/decks', builder: (context, state) => const DecksPage()),
    GoRoute(
      path: '/deck/:id',
      builder: (context, state) => DeckDetailPage(deckId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/deck/:id/settings',
      builder: (context, state) => DeckSettingsPage(deckId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/card/:id',
      builder: (context, state) => CardDetailPage(cardId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/card/:id/history',
      builder: (context, state) => CardHistoryPage(cardId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(path: '/import', builder: (context, state) => const ImportPage()),
    GoRoute(path: '/trash', builder: (context, state) => const TrashPage()),
    GoRoute(path: '/stats', builder: (context, state) => const StatsPage()),
    GoRoute(path: '/tags', builder: (context, state) => const TagsPage()),
    GoRoute(path: '/sync', builder: (context, state) => const SyncPage()),
    GoRoute(
      path: '/error',
      builder: (context, state) {
        final query = state.uri.queryParameters;
        return ErrorPage(
          title: query['title'],
          message: query['message'],
          detail: query['detail'],
          retryPath: query['retry'],
          retryLabel: query['label'],
        );
      },
    ),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) =>
          OnboardingPage(replay: state.uri.queryParameters['replay'] == '1'),
    ),
    GoRoute(path: '/session', builder: (context, state) => const SessionPage()),
    GoRoute(path: '/settings/scheduler', builder: (context, state) => const SchedulerPage()),
    GoRoute(path: '/settings/appearance', builder: (context, state) => const AppearancePage()),
    GoRoute(path: '/settings/a11y', builder: (context, state) => const A11yPage()),
    GoRoute(path: '/settings/data', builder: (context, state) => const DataPage()),
    GoRoute(path: '/settings/about', builder: (context, state) => const AboutPage()),
  ],
  errorBuilder: (context, state) => ErrorPage(
    message: '页面不存在：${state.uri}',
    detail: '这个地址可能已经改名或被移除；点下面的按钮可以回到复习。',
    retryPath: '/review',
    retryLabel: '回到复习',
  ),
);
