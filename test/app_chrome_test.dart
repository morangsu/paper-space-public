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

  testWidgets('主壳：窄屏底部导航，选中项跟随 currentIndex', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpAt(
      tester,
      400,
      AppNavChrome(currentIndex: 2, onSelect: (_) {}, child: page),
    );
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 2);
    expect(find.byType(NavigationRail), findsNothing);
  });
}
