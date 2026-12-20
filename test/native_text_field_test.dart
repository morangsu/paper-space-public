import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

void main() {
  testWidgets('NativeTextField fallback 在主机测试中支持 enterText', (tester) async {
    final c = TextEditingController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NativeTextField(controller: c))));
    await tester.enterText(find.byType(TextField).first, 'hello');
    await tester.pump();
    expect(c.text, 'hello');
  });
}