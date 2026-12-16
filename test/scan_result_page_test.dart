import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ocr/ocr_result.dart';
import 'package:paper_space/features/ocr/scan_result_page.dart';

/// 识别结果页的交互回归（2026-12-16）：
/// 1) 结果页原本把 viewInsets 又加进底栏 padding，键盘弹出时中间出现大段空白；
/// 2) 键盘弹出时图片区应自动收起、编辑区能用满剩余高度；
/// 3) 缩略图可全屏放大（真机上用户常要和纸质材料对照）。
void main() {
  // 1×1 透明 PNG，避免 Image.file 走失败分支。
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  late Directory tmp;
  late String imagePath;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('scan_result_');
    final file = File('${tmp.path}/scan.png')..writeAsBytesSync(png);
    imagePath = file.path;
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  OcrResult makeResult() => OcrResult(
        blocks: const [
          OcrBlock(text: '实验目的', confidence: 0.99, left: 0, top: 0, right: 10, bottom: 10),
          OcrBlock(text: '继续编辑这一行', confidence: 0.5, left: 0, top: 20, right: 10, bottom: 30),
        ],
        outcome: OcrOutcome.success,
      );

  Future<void> pump(WidgetTester tester, {double bottomInset = 0}) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 800),
              viewInsets: EdgeInsets.only(bottom: bottomInset),
            ),
            child: ScanResultPage(imagePath: imagePath, result: makeResult()),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('无键盘时显示图片区，且有全屏放大入口', (tester) async {
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-image-open')), findsOneWidget);
    expect(find.byTooltip('放大图片'), findsOneWidget);
    expect(find.byTooltip('收起图片'), findsOneWidget);
  });

  testWidgets('点收起图片后图片区隐藏，点展开又出现', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('收起图片'));
    await tester.pump();
    expect(find.byKey(const ValueKey('scan-image-open')), findsNothing);
    expect(find.byKey(const ValueKey('scan-image-toggle')), findsOneWidget);
    expect(find.text('展开图片'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scan-image-toggle')));
    await tester.pump();
    expect(find.byKey(const ValueKey('scan-image-open')), findsOneWidget);
  });

  testWidgets('键盘弹出时图片自动收起，编辑区不被图片挤占', (tester) async {
    await pump(tester, bottomInset: 0);
    expect(find.byKey(const ValueKey('scan-image-open')), findsOneWidget);
    // 模拟键盘弹出：重建页面并带上较大的 viewInsets。
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 800),
              viewInsets: const EdgeInsets.only(bottom: 300),
            ),
            child: ScanResultPage(imagePath: imagePath, result: makeResult()),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('scan-image-open')), findsNothing);
    expect(find.byKey(const ValueKey('scan-image-toggle')), findsOneWidget);
  });

  testWidgets('点缩略图打开全屏查看，可关闭', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('scan-image-open')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭图片'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭图片'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('关闭图片'), findsNothing);
  });

  testWidgets('键盘弹出时底栏只贴键盘上沿，不额外垫一块空白', (tester) async {
    await pump(tester, bottomInset: 300);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.resizeToAvoidBottomInset, isNot(false));
    // 底栏 padding 不应再叠加 viewInsets（否则就是真机上那大段空白）。
    final bottom = find.textContaining('已选');
    expect(bottom, findsOneWidget);
    final renderBox = tester.renderObject<RenderBox>(bottom);
    final pos = renderBox.localToGlobal(Offset.zero);
    expect(pos.dy + renderBox.size.height, lessThan(800.0));
  });
}
