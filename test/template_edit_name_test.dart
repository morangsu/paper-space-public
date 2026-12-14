import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/templates.dart';

/// 「编辑保存」路径下的名字语义（v3.10）。
///
/// 这条最容易改错：
///   · **正常模板**编辑保存 → 名字必须**保持原样**（不能变成「X 2」）
///   · **旧数据里重名**的模板编辑保存 → 自动改成唯一名（自愈）
///
/// 两者都靠 `uniqueName(name, excludeId: 自己的 id)`：
/// 自己正在用的名字不算占用，所以正常模板原样通过；重名的那个
/// 会被另一个（不同 id）占用，于是顺延出序号。
void main() {
  late AppDatabase db;
  late TemplateStore store;

  setUp(() {
    db = AppDatabase.inMemory();
    store = TemplateStore(db);
  });
  tearDown(() async => db.close());

  const fields = [
    TemplateField(key: 'field1', label: '正面'),
    TemplateField(key: 'field2', label: '反面'),
  ];

  /// 模拟 UI 的「编辑保存」：对话框返回原名，交给 uniqueName 定稿。
  Future<String> saveEdit(CardTemplate t, String typedName) =>
      store.uniqueName(typedName, excludeId: t.id);

  test('正常模板编辑后名字不变（不会被加上序号）', () async {
    final t = await store.create(name: '单词卡', fields: fields);
    // 用户不改名，直接点保存。
    final finalName = await saveEdit(t, '单词卡');
    expect(finalName, '单词卡', reason: '自己正在用的名字不算占用');
  });

  test('改了名字也能正常保存新名字', () async {
    final t = await store.create(name: '单词卡', fields: fields);
    final finalName = await saveEdit(t, '英语单词卡');
    expect(finalName, '英语单词卡');
  });

  test('旧数据重名时，编辑保存会自动改名（自愈）', () async {
    // 旧版本留下的两个同名模板（绕过 uniqueName 直接写）。
    await store.create(name: '正反面 副本', fields: fields);
    final second = await store.create(name: '正反面 副本', fields: fields);

    // 用户编辑第二个，名字不动直接保存。
    final finalName = await saveEdit(second, '正反面 副本');
    expect(finalName, '正反面 副本 2', reason: '另一个同名的还在，必须顺延');

    await store.update(second.copyWith(name: finalName));
    final names = [for (final t in await store.load()) t.name];
    expect(names.where((n) => n == '正反面 副本').length, 1);
    expect(names.toSet().length, names.length, reason: '全部唯一');
  });

  test('改名撞到别的模板时也避开', () async {
    final a = await store.create(name: '甲', fields: fields);
    await store.create(name: '乙', fields: fields);
    final finalName = await saveEdit(a, '乙');
    expect(finalName, '乙 2');
  });
}
