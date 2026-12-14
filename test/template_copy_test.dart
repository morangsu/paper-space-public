import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/cards/template_editor_dialog.dart';
import 'package:paper_space/features/cards/templates.dart';

/// v3.1.1 真机 bug 回归：模板「以此为模板新建」必须真的写进库。
///
/// 原先复制走 update(id: 0)，store 抛「模板不存在」被异步回调吞掉，
/// 对话框关闭、没有任何提示、库里什么都没写。
void main() {
  late AppDatabase db;
  late TemplateStore store;

  setUp(() {
    db = AppDatabase.inMemory();
    store = TemplateStore(db);
  });
  tearDown(() async => db.close());

  test('create 能存下第二个模板并读回（复制的落库路径）', () async {
    final first = await store.create(
      name: '单词',
      fields: const [TemplateField(key: 'field1', label: 'word')],
    );
    final second = await store.create(
      name: '单词 副本',
      fields: const [
        TemplateField(key: 'field1', label: 'word'),
        TemplateField(key: 'field2', label: '配图', type: FieldType.image),
      ],
    );

    final all = await store.load();
    final custom = all.where((t) => !t.builtin).toList();
    expect(custom, hasLength(2));
    expect(custom.map((t) => t.name), containsAll(['单词', '单词 副本']));
    expect(second.id, isNot(first.id), reason: 'id 必须不同');
    expect(custom.last.fields.last.type, FieldType.image, reason: '图片字段要保住');
  });

  test('update 对不存在的 id 抛错（调用方必须能被发现，不能静默吞掉）', () async {
    await expectLater(
      store.update(
        const CardTemplate(
          id: 0,
          name: '不存在的模板',
          builtin: false,
          fields: [TemplateField(key: 'field1', label: 'x')],
        ),
      ),
      throwsA(isA<StateError>()),
    );
  });

  // 真机 bug：加了「配图」字段但名字没填，保存后它凭空消失。
  // 界面里加了一行、保存后没了，等于丢用户输入。
  testWidgets('字段名没填时拒绝保存并提示，不静默丢掉该字段', (tester) async {
    String? reported;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                final saved = await showDialog<CardTemplate>(
                  context: context,
                  builder: (_) => const TemplateEditorDialog(),
                );
                reported = saved == null ? 'null' : saved.name;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.byType(TextField).first, '图文');
    await tester.pump();
    // 唯一那个字段的名字留空，直接点保存。
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 对话框不关（返回 null 说明还在等），并给出明确提示。
    expect(find.textContaining('还没填名字'), findsOneWidget);
    expect(reported, isNull);
  });

  test('模板名与图片字段一起重载后不丢（快照读回）', () async {
    await store.create(
      name: '图文',
      fields: const [
        TemplateField(key: 'field1', label: 'word'),
        TemplateField(key: 'field2', label: '配图', type: FieldType.image),
      ],
    );
    final reloaded = (await store.load()).where((t) => t.name == '图文').single;
    expect(reloaded.fields.map((f) => f.type), [FieldType.text, FieldType.image]);
    expect(reloaded.fields.map((f) => f.label), ['word', '配图']);
  });
}
