import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

Future<void> _bootOverview(
  WidgetTester tester, {
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = AppDatabase.inMemory();
  addTearDown(() async => db.close());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PaperSpaceApp(),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  appRouter.go('/overview');
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(find.text('总览'), findsOneWidget);
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _pumpFrames(tester);
}

void main() {
  testWidgets('总览「统计 ›」进入统计后按系统返回回到总览', (tester) async {
    await _bootOverview(tester);
    expect(find.text('今日进度'), findsOneWidget);
    await tester.tap(find.text('统计 ›'));
    await _pumpFrames(tester);
    expect(find.text('复习量与正确率'), findsOneWidget);
    expect(find.text('总览'), findsNothing);
    await _systemBack(tester);
    expect(find.text('今日进度'), findsOneWidget);
    expect(find.text('复习量与正确率'), findsNothing);
    expect(find.text('总览'), findsOneWidget);
  });

  testWidgets('总览快捷入口「统计」进入统计后按系统返回回到总览', (tester) async {
    await _bootOverview(tester);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('统计'), 300, scrollable: scrollable);
    await _pumpFrames(tester);
    await tester.tap(find.text('统计'));
    await _pumpFrames(tester);
    expect(find.text('复习量与正确率'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('复习量与正确率'), findsNothing);
    expect(find.text('总览'), findsOneWidget);
  });

  testWidgets('总览快捷入口「同步」进入同步后按系统返回回到总览', (tester) async {
    await _bootOverview(tester);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('同步'), 300, scrollable: scrollable);
    await _pumpFrames(tester);
    await tester.tap(find.text('同步'));
    await _pumpFrames(tester);
    expect(find.text('两台设备，一个同步文件，口令加密'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('两台设备，一个同步文件，口令加密'), findsNothing);
    expect(find.text('总览'), findsOneWidget);
  });

  testWidgets('总览空状态「去刷题」进入刷题后按系统返回回到总览', (tester) async {
    await _bootOverview(tester);
    expect(find.text('去刷题'), findsOneWidget);
    await tester.tap(find.text('去刷题'));
    await _pumpFrames(tester);
    expect(find.text('独立于 FSRS · 临时高强度刷题'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('今日进度'), findsOneWidget);
    expect(find.text('去刷题'), findsOneWidget);
  });

  testWidgets('复习页空状态提供「去刷题」入口', (tester) async {
    await _bootOverview(tester);
    appRouter.go('/review');
    await _pumpFrames(tester);
    expect(find.text('去刷题'), findsOneWidget);
    await tester.tap(find.text('去刷题'));
    await _pumpFrames(tester);
    expect(find.text('独立于 FSRS · 临时高强度刷题'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('去刷题'), findsOneWidget);
  });

  testWidgets('宽屏 rail 显示「刷题」入口并可进入/返回', (tester) async {
    await _bootOverview(tester, size: const Size(800, 900));
    final railPractice = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('刷题'),
    );
    expect(railPractice, findsOneWidget);
    await tester.tap(railPractice);
    await _pumpFrames(tester);
    expect(find.text('独立于 FSRS · 临时高强度刷题'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('今日进度'), findsOneWidget);
  });
} 
