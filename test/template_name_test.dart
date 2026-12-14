import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/templates.dart';

/// 模板名唯一性（v3.10）。
///
/// 为什么这是个**数据正确性**问题、不是「看着别扭」：
/// 模板没有稳定标识，卡片快照里存的是**模板名**，
/// `countCardsUsingTemplate` 靠 `snap['name'] == templateName` 统计用量。
/// 两个同名模板会互相串：
///   · 各 1 张卡的两个模板，界面上**都显示「2 张在用」**
///   · 于是删掉其中一个时会被另一个的卡挡住（或反过来误放行）
///
/// 真机数据里就有两个「正反面 副本」——复制时硬编码
/// `'${template.name} 副本'`，连点两次必然重名。
void main() {
  late AppDatabase db;
  late TemplateStore store;

  setUp(() {
    db = AppDatabase.inMemory();
    store = TemplateStore(db);
  });
  tearDown(() async => db.close());

  Future<CardTemplate> make(String name) =>
      store.create(name: name, fields: const [
        TemplateField(key: 'field1', label: '正面'),
        TemplateField(key: 'field2', label: '反面'),
      ]);

  test('首次使用原名字', () async {
    expect(await store.uniqueName('单词卡'), '单词卡');
  });

  test('重名时依次加序号', () async {
    await make('单词卡');
    expect(await store.uniqueName('单词卡'), '单词卡 2');

    await make('单词卡 2');
    expect(await store.uniqueName('单词卡'), '单词卡 3');
  });

  test('复制两次不会得到两个「副本」', () async {
    // 还原真机路径：复制内置「正反面」→ 得到「正反面 副本」。
    final first = await store.uniqueName('正反面 副本');
    await make(first);
    final second = await store.uniqueName('正反面 副本');

    expect(first, '正反面 副本');
    expect(second, '正反面 副本 2');
    expect(first == second, isFalse, reason: '两个副本名必须不同');
  });

  test('内置模板名也不许占用', () async {
    // 否则新模板会跟「正反面/填空/选择」在胶囊条上撞名。
    expect(await store.uniqueName('正反面'), '正反面 2');
    expect(await store.uniqueName('填空'), '填空 2');
    expect(await store.uniqueName('选择'), '选择 2');
  });

  test('重命名自己不算占用（excludeId）', () async {
    final t = await make('单词卡');
    // 不改名直接保存，不该变成「单词卡 2」。
    expect(await store.uniqueName('单词卡', excludeId: t.id), '单词卡');
  });

  test('重命名撞到别人仍然要避开', () async {
    await make('甲');
    final b = await make('乙');
    expect(await store.uniqueName('甲', excludeId: b.id), '甲 2');
  });

  test('空名字落到「未命名模板」并避免重名', () async {
    expect(await store.uniqueName('   '), '未命名模板');
    await make('未命名模板');
    expect(await store.uniqueName(''), '未命名模板 2');
  });

  test('两个同名模板确实会把用量算串（说明为什么必须唯一）', () async {
    // 这条是「缺陷存在性」的证据，不是期望行为。
    await make('A');
    await make('A'); // 绕过 uniqueName 直接建，模拟旧版本留下的数据。
    final all = await store.load();
    final same = all.where((t) => t.name == 'A').length;
    expect(same, 2, reason: '直接 create 目前允许重名——UI 层必须挡住');
  });
}
