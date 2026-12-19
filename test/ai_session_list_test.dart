import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_config_store.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/ai/ai_session_list.dart';
import 'package:paper_space/features/ai/ai_secret_store.dart';
import 'package:paper_space/features/ai/ai_settings_page.dart';
import 'package:paper_space/features/ai/ai_session_page.dart';
import 'package:paper_space/features/decks/models.dart';

/// 契约 §3.6 / §7.12：宽屏可选常驻会话列表 + 会话记忆。
///
/// 覆盖三件此前不成立的事：
///   1. 开关**落库**（以前只 setState，关掉后进会话页又变回常驻）
///   2. 常驻列在宽屏出现、窄屏不出现
///   3. 抽屉真实可用（关闭按钮 / Esc / 点会话后自动关闭并跳转）
void main() {
  late AppDatabase db;
  late DriftAiRepository repo;

  setUp(() async {
    db = AppDatabase.inMemory();
    repo = DriftAiRepository(db);
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
  });
  tearDown(() async => db.close());

  Deck testDeck() => Deck(
    id: 1,
    name: '日语 N2',
    config: DeckConfig.defaults,
    createdAt: DateTime(2026, 1, 1),
  );

  void sizeTo(WidgetTester tester, double w, double h) {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  // 密钥存储必须换成内存实现：真实实现走 Keystore 平台通道，测试里永远不返回，
  // 会话页就卡在 _loading 的 CircularProgressIndicator 上（pumpAndSettle 超时）。
  Widget wrap(Widget home) => ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentDeckProvider.overrideWithValue(testDeck()),
      aiSecretStoreProvider.overrideWithValue(InMemoryAiSecretStore()),
    ],
    child: MaterialApp(
      theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
      home: home,
    ),
  );

  testWidgets('宽屏常驻开关：默认开，写库后读回 false', (tester) async {
    final store = AiCloudConfigStore(db);
    expect(await store.loadWideSessionList(), isTrue);
    await store.saveWideSessionList(false);
    expect(await store.loadWideSessionList(), isFalse);
    // 「默认记住」默认关：契约 §3.6 要求「需用户点确认才写入」。
    expect(await store.loadRememberMemoryByDefault(), isFalse);
    await store.saveRememberMemoryByDefault(true);
    expect(await store.loadRememberMemoryByDefault(), isTrue);
  });

  testWidgets('设置·AI 的常驻开关真的落库（以前只 setState，重进就复位）', (tester) async {
    await tester.pumpWidget(wrap(const AiSettingsPage()));
    await tester.pumpAndSettle();

    final store = AiCloudConfigStore(db);
    expect(await store.loadWideSessionList(), isTrue);

    // 「会话列表」块在云端配置下面。ListView 的 children 也是懒构建的，
    // 未见过的条目根本不在树里，必须手动滚；页面有多个 Scrollable，
    // 所以要显式指定滚这一个。
    final tile = find.text('宽屏常驻会话列表');
    await tester.scrollUntilVisible(
      tile,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(await store.loadWideSessionList(), isFalse);
  });

  testWidgets('设置·AI 本地模型显示 OCR 已就绪，不再显示 v3 开放', (tester) async {
    await tester.pumpWidget(wrap(const AiSettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('PP-OCRv6_small'), findsOneWidget);
    expect(find.text('已就绪'), findsNWidgets(2));
    expect(find.text('本地 OCR 已启用（PP-OCRv6 small int8，不联网）。'), findsOneWidget);
    expect(find.text('v3 开放'), findsNothing);
  });

  testWidgets('宽屏出现常驻列，窄屏没有（窄屏留抽屉入口）', (tester) async {
    final session = await repo.createSession(title: '线粒体是什么');
    sizeTo(tester, 1400, 900);
    await tester.pumpWidget(wrap(AiSessionPage(sessionId: session.id)));
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    sizeTo(tester, 420, 900);
    await tester.pumpWidget(wrap(AiSessionPage(sessionId: session.id)));
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsNothing);
    expect(find.byTooltip('会话列表'), findsOneWidget);
  });

  testWidgets('窄屏：抽屉可打开、点会话后自动关闭并跳转', (tester) async {
    final main = await repo.createSession(title: '主会话');
    final other = await repo.createSession(title: '另一个会话');
    sizeTo(tester, 420, 900);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => AiSessionPage(sessionId: main.id),
        ),
        GoRoute(
          path: '/ai/session/:sid',
          builder: (context, state) =>
              Text('open-${state.pathParameters['sid']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentDeckProvider.overrideWithValue(testDeck()),
          aiSecretStoreProvider.overrideWithValue(InMemoryAiSecretStore()),
        ],
        child: MaterialApp.router(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('会话列表'));
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsOneWidget);
    expect(find.text('另一个会话'), findsWidgets);

    await tester.tap(find.text('另一个会话').last);
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsNothing);
    expect(find.text('open-${other.id}'), findsOneWidget);
  });

  testWidgets('抽屉关闭按钮与 Esc 都能关', (tester) async {
    final session = await repo.createSession(title: '主会话');
    sizeTo(tester, 420, 900);
    await tester.pumpWidget(wrap(AiSessionPage(sessionId: session.id)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('会话列表'));
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsNothing);

    await tester.tap(find.byTooltip('会话列表'));
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AiSessionListPanel), findsNothing);
  });

  testWidgets('消息上的「记下来」把 AI 回复存成会话记忆（不落卡片与笔记）', (tester) async {
    final session = await repo.createSession(title: '记一条');
    await repo.appendMessage(
      sessionId: session.id,
      role: AiRole.assistant,
      content: '线粒体是细胞的供能细胞器',
    );
    sizeTo(tester, 1400, 900);
    await tester.pumpWidget(wrap(AiSessionPage(sessionId: session.id)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('记下来'));
    await tester.pumpAndSettle();

    // 契约 §3.6：必须用户点确认才写入，所以默认弹确认卡，此时库里还是空的。
    expect(find.text('把这条记下来吗？'), findsOneWidget);
    expect(await repo.listMemories(sessionId: session.id), isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, '记下来'));
    await tester.pumpAndSettle();

    final memories = await repo.listMemories(sessionId: session.id);
    expect(memories.length, 1);
    expect(memories.first.scope, AiMemoryScope.session);
    expect(memories.first.content, contains('线粒体'));
    // 硬规则：记忆只是记忆，不动卡片与笔记。
    expect((await db.select(db.cards).get()).length, 0);
    expect((await db.select(db.notes).get()).length, 0);
  });
}
