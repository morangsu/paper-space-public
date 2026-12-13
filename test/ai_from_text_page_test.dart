import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_from_text_page.dart';
import 'package:paper_space/features/ai/ai_repository.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  Future<void> pumpPage(WidgetTester tester) async {
    // 页面里用了 context.push('/ai/drafts')，需要真实的 GoRouter。
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const AiFromTextPage()),
        GoRoute(
          path: '/ai/drafts',
          builder: (context, state) => const Text('草稿审阅'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('粘贴文本后逐条预览解析结果', (tester) async {
    await pumpPage(tester);
    await tester.enterText(
      find.byType(TextField).first,
      'Q: 一\nA: 甲\nQ: 二\nA: 乙',
    );
    await tester.pumpAndSettle();

    expect(find.text('解析出 2 张卡'), findsOneWidget);
    expect(find.text('一'), findsOneWidget);
    expect(find.text('二'), findsOneWidget);
  });

  testWidgets('缺答案的条目给出提示而不是静默丢弃', (tester) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField).first, 'Q: 一\nA: 甲\nQ: 只有问题');
    await tester.pumpAndSettle();

    expect(find.textContaining('缺答案已跳过'), findsOneWidget);
  });

  testWidgets('没有任何标记时提示不清楚', (tester) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField).first, '一段普通文字');
    await tester.pumpAndSettle();

    expect(find.text('还没解析出卡片'), findsOneWidget);
  });

  testWidgets('存为草稿只进草稿箱，不直接写卡片', (tester) async {
    await pumpPage(tester);
    await tester.enterText(
      find.byType(TextField).first,
      'Q: 一\nA: 甲\nQ: 二\nA: 乙',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('存为草稿'));
    await tester.pumpAndSettle();

    final drafts = await DriftAiRepository(db).listDrafts();
    expect(drafts, hasLength(2));
    expect(drafts.map((d) => d.front).toSet(), {'一', '二'});
    // 硬规则：没有直接生成卡片。
    expect(await db.select(db.cards).get(), isEmpty);
    expect(await db.select(db.notes).get(), isEmpty);
  });
}
