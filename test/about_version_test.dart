import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/app_version.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/settings/settings_detail_pages.dart';

/// 关于页里的版本号必须与 appVersionString 一致（以前写死 2.1.0，优化清单 P0-3）。
void main() {
  testWidgets('关于页显示构建注入的版本号', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const AboutPage(),
      ),
    );
    await tester.pump();

    expect(find.text('版本'), findsOneWidget);
    expect(find.text(appVersionString), findsOneWidget);
    expect(find.text('2.1.0'), findsNothing);
  });

  testWidgets('关于页显示 LGPL 声明并可打开开源许可页', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const AboutPage(),
      ),
    );
    await tester.pump();

    expect(find.text('开源许可与 LGPL 声明'), findsOneWidget);
    expect(find.textContaining('LGPL-3.0-or-later'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('about-licenses-button')));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
