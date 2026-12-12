import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/error/diagnostics.dart';
import 'package:paper_space/features/error/error_page.dart';

ThemeData _theme() =>
    buildPaperTheme(c: paperLight, brightness: Brightness.light);

void main() {
  testWidgets('故障页展示消息、详情与重试按钮', (tester) async {
    final store = DiagnosticsStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: ErrorPage(
          message: '磁盘空间不足',
          detail: '保存失败，草稿已保留。',
          retryPath: '/review',
          retryLabel: '回到复习',
          store: store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('出错了'), findsOneWidget);
    expect(find.text('磁盘空间不足'), findsOneWidget);
    expect(find.text('保存失败，草稿已保留。'), findsOneWidget);
    expect(find.text('回到复习'), findsOneWidget);
    expect(find.text('复制诊断信息'), findsOneWidget);
    expect(find.text('最近错误'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有消息时用占位文案', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: ErrorPage(store: DiagnosticsStore()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('这里没有更具体的错误信息。'), findsOneWidget);
    // 无 retryPath 时按钮为「重试」。
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('最近错误可展示与清空', (tester) async {
    final store = DiagnosticsStore()
      ..record(StateError('boom'), source: 'async');
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: ErrorPage(message: '磁盘空间不足', store: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('最近错误'), findsOneWidget);
    expect(find.textContaining('StateError'), findsOneWidget);

    await tester.ensureVisible(find.text('清空'));
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();

    expect(find.text('最近错误'), findsNothing);
    expect(store.isEmpty, isTrue);
  });

  testWidgets('重试按 retryPath 跳转', (tester) async {
    final router = GoRouter(
      initialLocation: '/error',
      routes: [
        GoRoute(
          path: '/error',
          builder: (context, state) => ErrorPage(
            message: '磁盘空间不足',
            retryPath: '/review',
            retryLabel: '回到复习',
            store: DiagnosticsStore(),
          ),
        ),
        GoRoute(
          path: '/review',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('复习页占位'))),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(routerConfig: router, theme: _theme()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('回到复习'));
    await tester.pumpAndSettle();

    expect(find.text('复习页占位'), findsOneWidget);
  });

  testWidgets('未知路由落到故障页', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    appRouter.go('/nope');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('页面不存在'), findsOneWidget);
    expect(find.text('回到复习'), findsOneWidget);
  });
}
