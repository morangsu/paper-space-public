import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/typing_dots.dart';

void main() {
  testWidgets('渲染三个点', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const Scaffold(body: TypingDots()),
      ),
    );
    await tester.pump();
    // 三个圆点 = 三个 Opacity 包住的 Container。
    expect(find.byType(Opacity), findsNWidgets(3));
    // 动画是常驻循环的，不能用 pumpAndSettle（永远不 settle）。
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('减少动效时退化为静态三点', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const Scaffold(body: TypingDots(reduceMotion: true)),
      ),
    );
    await tester.pump();
    // 静态分支：三个点始终不透明（不随时间变化）。
    final opacities = tester.widgetList<Opacity>(find.byType(Opacity));
    expect(opacities, hasLength(3));
    expect(opacities.every((o) => o.opacity == 1.0), isTrue);
  });
}
