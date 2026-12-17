import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:paper_space/app/app_shell.dart';
import 'package:paper_space/core/theme/tokens.dart';

void main() {
  Future<void> pumpAt(WidgetTester tester, double width, Widget child) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: child,
      ),
    );
  }

  const page = Scaffold(body: Center(child: Text('page')));

  testWidgets('壳外页面：800dp 给 rail，1200dp 给侧栏', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpAt(tester, 800, const ShelledPage(child: page));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    // 壳外页面没有一级入口被选中
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      isNull,
    );
    expect(find.text('page'), findsOneWidget);

    await pumpAt(tester, 1200, const ShelledPage(child: page));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byIcon(Icons.auto_stories), findsOneWidget);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('壳外页面：400dp 不加壳（手机仍是整屏推入）', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpAt(tester, 400, const ShelledPage(child: page));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('壳外页面：mobileBottomNav 打开后手机上也有底栏，平板仍走侧栏', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 手机：默认不加壳，显式打开才有底栏（AI 会话页用这个）。
    await pumpAt(
      tester,
      400,
      const ShelledPage(mobileBottomNav: true, child: page),
    );
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    // 平板：仍是 rail，不是底栏——打开开关不影响宽屏。
    await pumpAt(
      tester,
      800,
      const ShelledPage(mobileBottomNav: true, child: page),
    );
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('主壳：窄屏底部导航 5 项，选中项跟随 currentIndex 且按默认顺序', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpAt(
      tester,
      400,
      AppNavChrome(currentIndex: 2, onSelect: (_) {}, child: page),
    );
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.destinations.length, 5);
    // v2 契约 §7.3：手机默认顺序 设置 · AI · 总览 · 复习 · 卡库。
    expect(kDefaultMobileNavOrder, [
      'settings',
      'ai',
      'overview',
      'review',
      'library',
    ]);
    // currentIndex 是 kNavDestinations 的下标（2 = 卡库），映射到手机顺序的第 5 项。
    expect(bar.selectedIndex, 4);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('断点：639 底部导航，640 起图标轨，1024 起侧栏', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpAt(
      tester,
      639,
      AppNavChrome(currentIndex: 0, onSelect: (_) {}, child: page),
    );
    expect(find.byType(NavigationBar), findsOneWidget);

    await pumpAt(tester, 640, const ShelledPage(child: page));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await pumpAt(tester, 1023, const ShelledPage(child: page));
    expect(find.byType(NavigationRail), findsOneWidget);

    await pumpAt(tester, 1024, const ShelledPage(child: page));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byIcon(Icons.auto_stories), findsOneWidget);
  });

  testWidgets('宽屏 rail 与侧栏提供「刷题」入口', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var taps = 0;
    await pumpAt(
      tester,
      800,
      AppNavChrome(
        currentIndex: null,
        onSelect: (_) {},
        onPractice: () => taps++,
        child: page,
      ),
    );
    expect(find.text('刷题'), findsOneWidget);
    await tester.tap(find.text('刷题'));
    expect(taps, 1);

    await pumpAt(
      tester,
      1200,
      AppNavChrome(
        currentIndex: null,
        onSelect: (_) {},
        onPractice: () => taps++,
        child: page,
      ),
    );
    expect(find.text('刷题'), findsOneWidget);
    await tester.tap(find.text('刷题'));
    expect(taps, 2);
  });
}
