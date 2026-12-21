import 'package:go_router/go_router.dart';

import '../features/ai/ai_drafts_page.dart';
import '../features/ai/ai_from_text_page.dart';
import '../features/ai/ai_page.dart';
import '../features/ai/bge_bench_page.dart';
import '../features/ai/ai_session_page.dart';
import '../features/ai/ai_settings_page.dart';
import '../features/ai/ai_sessions_page.dart';
import '../features/cards/card_detail_page.dart';
import '../features/cards/card_history_page.dart';
import '../features/cards/editor_page.dart';
import '../features/cards/template_manager_page.dart';
import '../features/cards/library_page.dart';
import '../features/decks/deck_detail_page.dart';
import '../features/decks/deck_settings_page.dart';
import '../features/decks/decks_page.dart';
import '../features/decks/models.dart';
import '../features/review/fsrs_optimizer_page.dart';
import '../core/onboarding_gate.dart';
import '../features/error/error_page.dart';
import '../features/import/import_page.dart';
import '../features/ocr/ocr_result.dart';
import '../features/ocr/scan_page.dart';
import '../features/ocr/scan_result_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/overview/overview_page.dart';
import '../features/practice/practice_bank_page.dart';
import '../features/practice/practice_exam_page.dart';
import '../features/practice/practice_import.dart';
import '../features/practice/practice_models.dart';
import '../features/practice/practice_page.dart';
import '../features/practice/practice_session_page.dart';
import '../features/practice/practice_sync_page.dart';
import '../features/practice/practice_weakness.dart';
import '../features/review/mix_result_page.dart';
import '../features/review/mix_session_page.dart';
import '../features/review/review_page.dart';
import '../features/review/session_page.dart';
import '../features/settings/reminder_page.dart';
import '../features/settings/settings_detail_pages.dart';
import '../features/settings/settings_page.dart';
import '../features/tts/tts_settings_page.dart';
import '../features/stats/stats_page.dart';
import '../features/sync/sync_page.dart';
import '../features/tags/tags_page.dart';
import '../features/trash/trash_page.dart';
import 'app_shell.dart';

/// 解析 `?cards=1,2,3`：忽略非法项、去重、保序。
List<int> parseCardIds(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final seen = <int>{};
  final out = <int>[];
  for (final part in raw.split(',')) {
    final id = int.tryParse(part.trim());
    if (id == null || id <= 0) continue;
    if (seen.add(id)) out.add(id);
  }
  return out;
}

/// 22 条上线路由：14 条来自 design/handoff/flutter-mapping.md §4，
/// 外加 /import、/trash（M1b）、/stats（附录 C）、/card/:id/history（附录 D）、
/// /tags（附录 F）、/onboarding（附录 G）、/error（附录 H）与 /sync（附录 I）。
final appRouter = GoRouter(
  initialLocation: '/overview',
  // 首启引导门（附录 G）：main 依 app_settings.onboarding_done 设置，完成后置 false。
  redirect: (context, state) {
    if (onboardingRequired && state.matchedLocation != '/onboarding') {
      return '/onboarding';
    }
    // 启动页偏好：只在首次落地时改写一次，之后清空，避免劫持用户的手动导航。
    final boot = bootStartLocation;
    if (boot != null &&
        state.matchedLocation == '/overview' &&
        boot != '/overview') {
      bootStartLocation = null;
      return boot;
    }
    bootStartLocation = null;
    return null;
  },
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/overview',
              builder: (context, state) => const OverviewPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/review',
              builder: (context, state) => const ReviewPage(),
            ),
            // v3.0.1：多学科混合复习。**与 /review 并列为本分支的根路由**，
            // 不能写成 /review 的子路由：go_router 会把父页一起建出来，
            // ReviewPage 的 _autoKick 会在后台开一个单科会话并占掉该科
            // 当天的额度（2026-12-15 真机：进混合复习时 V35test 被预留
            // 20 复习 + 19 新卡）。并列根路由时底部导航仍停在「复习」。
            GoRoute(
              path: '/review/mix',
              builder: (context, state) => const MixReviewPage(),
              routes: [
                GoRoute(
                  path: 'result',
                  builder: (context, state) =>
                      MixResultPage(sessionId: state.uri.queryParameters['s']),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/library',
              builder: (context, state) => const LibraryPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/ai', builder: (context, state) => const AiPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsPage(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/editor',
      builder: (context, state) => ShelledPage(
        child: EditorPage(
          cardId: int.tryParse(state.uri.queryParameters['cardId'] ?? ''),
          // v3.4：识别结果页「填入正面/背面」「用选中的建卡」带正文进来。
          initialFront: state.uri.queryParameters['front'],
          initialBack: state.uri.queryParameters['back'],
        ),
      ),
    ),
    // v3.4 契约 §2.5：扫描取景 + 识别结果。
    //
    // 两者都**不进底部导航**：扫描是一次性动作，做完就回卡库/编辑器，
    // 给了 tab 反而让人以为那是一个常驻页面。
    GoRoute(
      path: '/scan',
      builder: (context, state) => const ShelledPage(child: ScanPage()),
    ),
    GoRoute(
      path: '/scan/result',
      builder: (context, state) {
        final extra = state.extra;
        if (extra is! ({String path, OcrResult result})) {
          // 直接开链接/热重载丢 extra 时不要白屏：回扫描页重来。
          return const ShelledPage(child: ScanPage());
        }
        return ShelledPage(
          child: ScanResultPage(imagePath: extra.path, result: extra.result),
        );
      },
    ),
    // v3.1：模板管理。入口固定在编辑器的「管理模板」（契约 §2.9）。
    GoRoute(
      path: '/templates',
      builder: (context, state) =>
          const ShelledPage(child: TemplateManagerPage()),
    ),
    GoRoute(
      path: '/decks',
      builder: (context, state) => const ShelledPage(child: DecksPage()),
    ),
    GoRoute(
      path: '/deck/:id',
      builder: (context, state) => ShelledPage(
        child: DeckDetailPage(deckId: int.parse(state.pathParameters['id']!)),
      ),
    ),
    GoRoute(
      path: '/deck/:id/settings',
      builder: (context, state) => ShelledPage(
        child: DeckSettingsPage(deckId: int.parse(state.pathParameters['id']!)),
      ),
    ),
    GoRoute(
      path: '/deck/:id/fsrs',
      builder: (context, state) {
        final extra = state.extra;
        return ShelledPage(
          child: FsrsOptimizerPage(
            deckId: int.parse(state.pathParameters['id']!),
            initialConfig: extra is DeckConfig ? extra : null,
          ),
        );
      },
    ),
    GoRoute(
      path: '/card/:id',
      builder: (context, state) => ShelledPage(
        child: CardDetailPage(cardId: int.parse(state.pathParameters['id']!)),
      ),
    ),
    GoRoute(
      path: '/card/:id/history',
      builder: (context, state) => ShelledPage(
        child: CardHistoryPage(cardId: int.parse(state.pathParameters['id']!)),
      ),
    ),
    GoRoute(
      path: '/import',
      builder: (context, state) => const ShelledPage(child: ImportPage()),
    ),
    GoRoute(
      path: '/practice',
      builder: (context, state) {
        final extra = state.extra;
        return ShelledPage(
          child: PracticePage(
            initialImport: extra is PracticeImportSource ? extra : null,
          ),
        );
      },
    ),
    GoRoute(
      path: '/practice/sync',
      builder: (context, state) => const ShelledPage(child: PracticeSyncPage()),
    ),
    GoRoute(
      path: '/practice/bank/:id',
      builder: (context, state) => ShelledPage(
        child: PracticeBankPage(bankId: state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/practice/session/:id',
      builder: (context, state) => ShelledPage(
        child: PracticeSessionPage(
          bankId: state.pathParameters['id']!,
          chapter: state.uri.queryParameters['chapter'],
          wrongOnly: state.uri.queryParameters['wrong'] == '1',
          questionId: state.uri.queryParameters['questionId'],
          questionIds: (state.uri.queryParameters['ids'] ?? '')
              .split(',')
              .where((id) => id.isNotEmpty)
              .toList(growable: false),
          resume: state.uri.queryParameters['resume'] == '1',
          shuffleOrder: state.uri.queryParameters['shuffle'] == '1',
          unansweredOnly: state.uri.queryParameters['unanswered'] == '1',
          types: {
            for (final raw in (state.uri.queryParameters['types'] ?? '').split(
              ',',
            ))
              if (parsePracticeQuestionType(raw) != null)
                parsePracticeQuestionType(raw)!,
          },
          aiQuestionIds: state.uri.queryParameters.containsKey('ai')
              ? (state.uri.queryParameters['ai'] ?? '')
                  .split(',')
                  .where((id) => id.isNotEmpty)
                  .toList(growable: false)
              : null,
          weakness: PracticeWeaknessType.fromWire(
            state.uri.queryParameters['weak'],
          ),
        ),
      ),
    ),
    GoRoute(
      path: '/practice/exam/:id',
      builder: (context, state) => ShelledPage(
        child: PracticeExamPage(
          bankId: state.pathParameters['id']!,
          chapter: state.uri.queryParameters['chapter'],
          count: int.tryParse(state.uri.queryParameters['count'] ?? '') ?? 20,
          timeLimitMinutes:
              int.tryParse(state.uri.queryParameters['minutes'] ?? '') ?? 20,
          shuffle: state.uri.queryParameters['shuffle'] != '0',
          resume: state.uri.queryParameters['resume'] == '1',
        ),
      ),
    ),
    GoRoute(
      path: '/trash',
      builder: (context, state) => const ShelledPage(child: TrashPage()),
    ),
    GoRoute(
      path: '/stats',
      builder: (context, state) => const ShelledPage(child: StatsPage()),
    ),
    // 阶段④：AI 会话。
    //
    // 手机上**保留底部导航**（以前是整屏推入、看不见导航栏）；
    // 平板/桌面仍是壳外页面，由 [ShelledPage] 补上 rail / 侧栏。
    // extendBodyBehindNav: false —— 输入框下方要留干净的 10px，不压在底栏上。
    GoRoute(
      path: '/ai/session/:id',
      builder: (context, state) => ShelledPage(
        mobileBottomNav: true,
        // kNavDestinations 里 AI 是第 4 项（下标 3）。
        mobileBottomNavIndex: navIndexById('ai'),
        extendBodyBehindNav: false,
        child: AiSessionPage(
          sessionId: int.parse(state.pathParameters['id']!),
          // 从卡库/复习页/卡片详情带进来的卡（逗号分隔的 id 列表）。
          pinnedCardIds: parseCardIds(state.uri.queryParameters['cards']),
          // 能力入口的预填提问（解释这张卡 / 生成相似卡 / 简化表述）。
          initialPrompt: state.uri.queryParameters['ask'],
        ),
      ),
    ),
    // 开发用：本地向量基准（仅 debug 可见，不参与正式用户路径）。
    GoRoute(
      path: '/ai/bge-bench',
      builder: (context, state) => const ShelledPage(child: BgeBenchPage()),
    ),
    GoRoute(
      path: '/ai/sessions',
      builder: (context, state) => const ShelledPage(child: AiSessionsPage()),
    ),
    GoRoute(
      path: '/ai/drafts',
      builder: (context, state) => const ShelledPage(child: AiDraftsPage()),
    ),
    // 「从文本生成卡」的粘贴入口（四宫格第三格以前没有真实落地）。
    GoRoute(
      path: '/ai/from-text',
      builder: (context, state) => const ShelledPage(child: AiFromTextPage()),
    ),
    GoRoute(
      path: '/tags',
      builder: (context, state) => const ShelledPage(child: TagsPage()),
    ),
    GoRoute(
      path: '/sync',
      builder: (context, state) => const ShelledPage(child: SyncPage()),
    ),
    GoRoute(
      path: '/error',
      builder: (context, state) {
        final query = state.uri.queryParameters;
        return ShelledPage(
          child: ErrorPage(
            title: query['title'],
            message: query['message'],
            detail: query['detail'],
            retryPath: query['retry'],
            retryLabel: query['label'],
          ),
        );
      },
    ),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) =>
          OnboardingPage(replay: state.uri.queryParameters['replay'] == '1'),
    ),
    GoRoute(path: '/session', builder: (context, state) => const SessionPage()),
    GoRoute(
      path: '/settings/scheduler',
      builder: (context, state) => const ShelledPage(child: SchedulerPage()),
    ),
    GoRoute(
      path: '/settings/ai',
      builder: (context, state) => const ShelledPage(child: AiSettingsPage()),
    ),
    GoRoute(
      path: '/settings/reminder',
      builder: (context, state) => const ShelledPage(child: ReminderPage()),
    ),
    GoRoute(
      path: '/settings/tts',
      builder: (context, state) => const ShelledPage(child: TtsSettingsPage()),
    ),
    GoRoute(
      path: '/settings/appearance',
      builder: (context, state) => const ShelledPage(child: AppearancePage()),
    ),
    GoRoute(
      path: '/settings/a11y',
      builder: (context, state) => const ShelledPage(child: A11yPage()),
    ),
    GoRoute(
      path: '/settings/data',
      builder: (context, state) => const ShelledPage(child: DataPage()),
    ),
    GoRoute(
      path: '/settings/about',
      builder: (context, state) => const ShelledPage(child: AboutPage()),
    ),
  ],
  errorBuilder: (context, state) => ShelledPage(
    child: ErrorPage(
      message: '页面不存在：${state.uri}',
      detail: '这个地址可能已经改名或被移除；点下面的按钮可以回到复习。',
      retryPath: '/review',
      retryLabel: '回到复习',
    ),
  ),
);
