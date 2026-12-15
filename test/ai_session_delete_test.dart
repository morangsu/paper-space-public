import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_session_list.dart';
import 'package:paper_space/features/ai/ai_repository.dart';

/// v3.0 契约 §2.2 / §2.3：消息删除与列表删除确认。
///
/// 真机手势模拟不可靠（adb swipe 会被系统返回手势吃掉），
/// 所以这里用 widget 测试直接驱动 confirmDismiss —— 那才是被验的逻辑。
void main() {
  AiSession session() => AiSession(
    id: 1,
    title: '测试会话',
    kind: AiSessionKind.thread,
    prompt: '',
    model: 'deepseek-flash',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  // PaperTheme.of 依赖祖先主题；裸 MaterialApp 会抛
  // "Null check operator used on a null value"。
  Widget wrap(Widget child) => MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: Scaffold(body: child),
  );

  testWidgets('会话列表左滑先弹确认框，取消则不删', (tester) async {
    var deleted = false;
    await tester.pumpWidget(
      wrap(
        AiSessionListTile(
          session: session(),
          onTap: () {},
          onDelete: () async {
            deleted = true;
          },
        ),
      ),
    );

    // 左滑触发 Dismissible 的 confirmDismiss。
    await tester.drag(find.byType(AiSessionListTile), const Offset(-500, 0));
    await tester.pumpAndSettle();

    // 确认框出现，且文案点明「软删除 + 可用彻底清除物理移除」。
    expect(find.text('删除这个会话？'), findsOneWidget);
    expect(
      find.textContaining('这是软删除'),
      findsOneWidget,
    );

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(deleted, isFalse, reason: '取消后不该删');
    expect(find.text('删除这个会话？'), findsNothing);
  });

  testWidgets('确认后才真的删', (tester) async {
    var deleted = false;
    await tester.pumpWidget(
      wrap(
        AiSessionListTile(
          session: session(),
          onTap: () {},
          onDelete: () async {
            deleted = true;
          },
        ),
      ),
    );

    await tester.drag(find.byType(AiSessionListTile), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(deleted, isTrue);
  });
}
