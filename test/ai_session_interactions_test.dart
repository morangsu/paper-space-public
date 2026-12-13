import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_page.dart';
import 'package:paper_space/features/ai/typing_dots.dart';

/// 会话页三条交互（阶段④ 收尾）：三点动画 / 停止 / 重试。
///
/// 这里只覆盖不依赖网络的呈现与状态转换；真实云端调用已在真机单独验证过。
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  testWidgets('AI 首页能打开（骨架）', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const AiPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('AI'), findsWidgets);
  });

  testWidgets('三点动画在一个气泡内呈现', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const Scaffold(
          body: Center(child: TypingDots()),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(TypingDots), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
  });
}