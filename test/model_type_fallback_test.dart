import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/cards/models.dart';

/// 旧版本读到新版本写入的类型时，**必须降级而不是崩溃**。
///
/// 改之前 fromWire 对未知值直接 throw —— 一条卡就能让整个卡库打不开。
void main() {
  test('三种内置类型正常解析', () {
    expect(NoteModelType.fromWire('basic'), NoteModelType.basic);
    expect(NoteModelType.fromWire('cloze'), NoteModelType.cloze);
    expect(NoteModelType.fromWire('choice'), NoteModelType.choice);
  });

  test('未知类型降级成 custom，不抛异常', () {
    expect(NoteModelType.fromWire('some_future_type'), NoteModelType.custom);
    expect(NoteModelType.fromWire(''), NoteModelType.custom);
  });

  test('custom 有可读标签（UI 上要显示得出来）', () {
    expect(NoteModelType.custom.label, '自定义');
    expect(NoteModelType.custom.wire, 'custom');
  });
}
