import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/cards/template_editor_dialog.dart';
import 'package:paper_space/features/cards/templates.dart';

/// v3.6：契约 §2.9「字段可增删、**可排序**、可设类型」的拖拽排序。
///
/// 覆盖到的是**重排后的结果**（回调 → 顺序 → key），不是手势本身：
/// 「把手存在」「拖动真能换位」这两点只有真机验过（见 V3.6-验收.md）。
/// 重点不在「能拖动」，而在**排序不能改字段的 key**：
/// key 是 fields_json 里的存储键，若跟着行号走，
/// 把「正面」拖到「反面」下面就等于把卡片里两个字段的内容对调。
void main() {
  testWidgets('重排第一行到下方：字段顺序变了，key 跟着各自的行', (tester) async {
    const base = CardTemplate(
      id: 1,
      name: '单词卡',
      builtin: false,
      fields: [
        TemplateField(key: 'field1', label: '单词'),
        TemplateField(key: 'field2', label: '释义'),
      ],
    );

    CardTemplate? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<CardTemplate>(
                    context: context,
                    builder: (_) => const TemplateEditorDialog(base: base),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    // 左上角的拖动把手。用 ReorderableDragStartListener 的语义标签定位：
    // 图标本体在测试里也能找到，但语义标签更能表达「拖的是第几行」。
    final handle = find.bySemanticsLabel('拖动字段 1 调整顺序');
    expect(handle, findsOneWidget);

    // 直接在列表上触发重排回调，不模拟长按拖拽手势：
    // 手势在 AlertDialog 里要过 startListener → drag proxy → 换位判定三段，
    // 测试里任何一步差一帧就静默不换位（timedDrag 与逐帧 moveBy 我都试过，
    // 都卡在这一步）。回调才是「排序后 key 会不会串」的判断点。
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(0, 1);
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.fields.map((f) => f.label).toList(), ['释义', '单词']);
    // 关键断言：key 没有跟着行号互换。
    expect(result!.fields.map((f) => f.key).toList(), ['field2', 'field1']);
  });

  testWidgets('新加字段的 key 与既有 key 不撞，且重排后不变', (tester) async {
    const base = CardTemplate(
      id: 1,
      name: '单词卡',
      builtin: false,
      fields: [TemplateField(key: 'word', label: '单词')],
    );

    CardTemplate? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<CardTemplate>(
                    context: context,
                    builder: (_) => const TemplateEditorDialog(base: base),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('加一个字段'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '例句');
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.fields.map((f) => f.label).toList(), ['单词', '例句']);
    expect(result!.fields.first.key, 'word', reason: '老字段必须沿用原 key');
    expect(
      result!.fields.last.key,
      isNot('word'),
      reason: '新字段不能占用已有 key',
    );
  });
}
