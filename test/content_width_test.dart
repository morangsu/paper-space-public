import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:paper_space/core/theme/paper_widgets.dart';

void main() {
  testWidgets('contentPadding：宽屏居中，窄屏保持原边距', (tester) async {
    Future<EdgeInsets> measure(double width) async {
      late EdgeInsets padding;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: Size(width, 900)),
          child: Builder(
            builder: (context) {
              padding = contentPadding(context, bottom: 32);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return padding;
    }

    final phone = await measure(360);
    expect(phone.left, 20);
    expect(phone.right, 20);
    expect(phone.top, 0);
    expect(phone.bottom, 32);

    final tablet = await measure(1200);
    expect(tablet.left, closeTo((1200 - kContentMaxWidth) / 2, 0.01));
    expect(tablet.left, tablet.right);
    expect(tablet.top, 0);

    // 800dp 的 rail 断点：仍然不够 840，保持 20dp。
    final rail = await measure(800);
    expect(rail.left, 20);
  });

  testWidgets('ContentWidth：超过上限收窄并居中，不足时原样放行', (tester) async {
    // 默认测试画布只有 800×600，先把视口放大到平板宽度，否则 SizedBox 会被钳住。
    tester.view.physicalSize = const Size(1400, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const key = Key('body');

    Future<void> pump(double width) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: 400,
              child: ContentWidth(child: Container(key: key)),
            ),
          ),
        ),
      );
    }

    await pump(1400);
    expect(tester.getSize(find.byKey(key)).width, kContentMaxWidth);
    expect(
      tester.getTopLeft(find.byKey(key)).dx,
      (1400 - kContentMaxWidth) / 2,
    );

    await pump(400);
    expect(tester.getSize(find.byKey(key)).width, 400);
    expect(tester.getTopLeft(find.byKey(key)).dx, 0);
  });
}
