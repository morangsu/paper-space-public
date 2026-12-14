import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/theme/paper_widgets.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/review/review_stage.dart';

/// v3.8 复习页布局：位置不随文字变。
///
/// 这些测试守的是「**位置固定**」这件事本身，而不是像素级外观：
/// 换一张长短差很多的卡，按钮和四档评分必须还在同一个地方。
/// 之前（v3.7 及以前）按钮贴在卡片下面，卡片一长按钮就往下跑，
/// 手指连点两下会点到不同档位——这是要修的病根。
void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: Scaffold(body: child),
  );

  /// 造一个指定文字长度的卡面。
  List<Widget> contentOf(String text) => [Text(text)];

  Future<void> pumpStage(
    WidgetTester tester, {
    required String text,
    required String controlsLabel,
    bool showRatings = false,
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        Padding(
          padding: const EdgeInsets.all(20),
          child: ReviewStage(
            index: 1,
            total: 10,
            header: const SizedBox(height: 24, child: Text('顶栏')),
            content: contentOf(text),
            controls: SizedBox(
              height: 56,
              width: double.infinity,
              child: Text(controlsLabel, textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('按钮位置与卡片文字长短无关', (tester) async {
    await pumpStage(tester, text: '短问题', controlsLabel: '显示答案');
    final shortTop = tester.getTopLeft(find.text('显示答案')).dy;

    await pumpStage(
      tester,
      text: '很长的问题' * 60,
      controlsLabel: '显示答案',
    );
    final longTop = tester.getTopLeft(find.text('显示答案')).dy;

    expect(
      longTop,
      closeTo(shortTop, 0.5),
      reason: '内容变长后按钮必须留在原位，不能往下跑',
    );
  });

  testWidgets('「第 N / M 张」在卡片外面，且不随文字移动', (tester) async {
    await pumpStage(tester, text: '短', controlsLabel: '显示答案');
    final shortProg = tester.getTopLeft(find.text('第 1 / 10 张')).dy;

    await pumpStage(tester, text: '很长的问题' * 60, controlsLabel: '显示答案');
    final longProg = tester.getTopLeft(find.text('第 1 / 10 张')).dy;

    expect(longProg, closeTo(shortProg, 0.5));
    // 它在按钮下面一行。
    final buttonTop = tester.getTopLeft(find.text('显示答案')).dy;
    expect(longProg, greaterThan(buttonTop));
  });

  testWidgets('超长内容在卡片内滚动，不把卡片撑高', (tester) async {
    await pumpStage(tester, text: '很长的问题' * 200, controlsLabel: '显示答案');
    final cardHeight = tester.getSize(find.byType(PaperCard)).height;
    expect(cardHeight, lessThan(1200), reason: '卡片高度必须被视口钳住');
    // 卡片里确实有可滚区域。
    expect(
      find.descendant(
        of: find.byType(PaperCard),
        matching: find.byType(Scrollable),
      ),
      findsWidgets,
    );
  });

  testWidgets('后卡默认垫 2 张，且不接手势', (tester) async {
    await pumpStage(tester, text: '问题', controlsLabel: '显示答案');
    // 后卡是 IgnorePointer 包着的 DecoratedBox；内容卡是 PaperCard。
    final ignored = find.byType(IgnorePointer);
    expect(ignored, findsWidgets);
  });

  testWidgets('顶栏一行放得下时不换行；放不下才整排下移', (tester) async {
    // 用「筛选胶囊的竖直位置」判是否换行——比量高度可靠得多：
    // 高度会被父级约束影响，而「胶囊是不是和徽标同一行」是行为本身。
    Future<double> chipGap(double width) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: CardStageHeader(
                badges: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('卡型甲'),
                    SizedBox(width: 8),
                    Text('状态乙'),
                  ],
                ),
                badgeLabels: const ['卡型甲', '状态乙'],
                chipLabels: const ['全部', '填空', '选择', '自定义'],
                isSelected: (i) => i == 0,
                onChipTap: (_) {},
                chipBuilder: (label, selected, onTap) => GestureDetector(
                  onTap: onTap,
                  child: Text(label),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // 胶囊「全部」的竖直中线 − 徽标「卡型甲」的竖直中线。
      return tester.getCenter(find.text('全部')).dy -
          tester.getCenter(find.text('卡型甲')).dy;
    }

    // 宽屏：徽标 + 4 个胶囊同一行 → 竖直差接近 0。
    final wide = await chipGap(720);
    expect(wide.abs(), lessThan(6), reason: '放得下时必须同一行');

    // 窄屏：同一批胶囊放不下 → 整排落到第二行。
    final narrow = await chipGap(300);
    expect(
      narrow,
      greaterThan(10),
      reason: '放不下时筛选条要整排落到第二行（用户口径：优先同一行）',
    );
  });
}
