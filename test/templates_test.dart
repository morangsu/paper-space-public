import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/templates.dart';

/// v3.1.0 契约 §2.9：模板存储。
/// 内置三个只读、自定义可增删改；存 app_settings，不新增表。
void main() {
  late AppDatabase db;
  late TemplateStore store;

  setUp(() {
    db = AppDatabase.inMemory();
    store = TemplateStore(db);
  });
  tearDown(() async => db.close());

  test('默认只有三个内置模板，顺序与契约一致', () async {
    final all = await store.load();
    expect(all, hasLength(3));
    expect(all.map((t) => t.name).toList(), ['正反面', '填空', '选择']);
    expect(all.every((t) => t.builtin), isTrue);
  });

  test('内置模板的字段键沿用 v1/v2，老数据不用迁移', () async {
    final all = await store.load();
    expect(all[0].fields.map((f) => f.key), ['front', 'back']);
    expect(all[1].fields.map((f) => f.key), ['text']);
    expect(all[2].fields.map((f) => f.key), ['question', 'options', 'answer']);
  });

  test('新自定义模板排在三个内置之后', () async {
    await store.create(
      name: '单词卡',
      fields: const [
        TemplateField(key: 'word', label: '单词'),
        TemplateField(key: 'meaning', label: '释义'),
      ],
    );
    final all = await store.load();
    expect(all, hasLength(4));
    expect(all.last.name, '单词卡');
    expect(all.last.builtin, isFalse);
    expect(all.last.fields.map((f) => f.key), ['word', 'meaning']);
  });

  test('自定义模板可改、可删', () async {
    final t = await store.create(
      name: 'A',
      fields: const [TemplateField(key: 'x', label: 'X')],
    );
    await store.update(
      t.copyWith(
        name: 'B',
        fields: const [TemplateField(key: 'y', label: 'Y')],
      ),
    );
    var all = await store.load();
    expect(all.last.name, 'B');
    expect(all.last.fields.single.key, 'y');

    await store.delete(t.id);
    all = await store.load();
    expect(all.where((e) => !e.builtin), isEmpty);
  });

  test('内置模板只读：update 抛错', () async {
    final builtin = (await store.load()).first;
    expect(() => store.update(builtin), throwsStateError);
  });

  test('删内置模板不生效（delete 只作用于自定义）', () async {
    await store.delete(1);
    final all = await store.load();
    expect(all.where((t) => t.builtin), hasLength(3));
  });

  test('坏 JSON 不会让模板列表整体崩掉', () async {
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: 'card_templates_json',
            value: '[{"name":"好","fields":[{"key":"a"}]}, not-json',
          ),
        );
    final all = await store.load();
    expect(all, hasLength(3), reason: '坏数据应该被跳过，内置仍可用');
  });

  test('字段类型枚举往返；未知值退化为 text', () {
    for (final t in FieldType.values) {
      expect(FieldType.fromWire(t.wire), t);
    }
    expect(FieldType.fromWire('bogus'), FieldType.text);
    expect(FieldType.fromWire(null), FieldType.text);
  });

  test('findByName 能找到内置与自定义', () async {
    await store.create(
      name: '单词卡',
      fields: const [TemplateField(key: 'w', label: 'W')],
    );
    expect((await store.findByName('正反面'))?.builtin, isTrue);
    expect((await store.findByName('单词卡'))?.name, '单词卡');
    expect(await store.findByName('不存在'), isNull);
  });
}
