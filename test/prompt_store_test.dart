import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/prompt_store.dart';

void main() {
  late AppDatabase db;
  late PromptStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = PromptStore(db);
  });
  tearDown(() => db.close());

  test('没改过时全部回落到出厂默认', () async {
    final all = await store.loadAll();
    expect(all.keys.toSet(), PromptStore.defaults.keys.toSet());
    for (final id in PromptStore.defaults.keys) {
      expect(await store.load(id), PromptStore.defaults[id]);
      expect(await store.isCustomized(id), isFalse);
    }
  });

  test('改一个不影响其他', () async {
    await store.save('explain', '用最简单的话解释');
    expect(await store.load('explain'), '用最简单的话解释');
    expect(await store.isCustomized('explain'), isTrue);
    // 其他仍是默认
    expect(await store.load('similar'), PromptStore.defaults['similar']);
  });

  test('存空串等于恢复默认（删掉这一行）', () async {
    await store.save('explain', '临时改动');
    expect(await store.isCustomized('explain'), isTrue);
    await store.save('explain', '');
    expect(await store.isCustomized('explain'), isFalse);
    expect(await store.load('explain'), PromptStore.defaults['explain']);
  });

  test('存回默认值也视为未自定义', () async {
    await store.save('explain', PromptStore.defaults['explain']!);
    expect(await store.isCustomized('explain'), isFalse);
  });

  test('前后空白被裁掉', () async {
    await store.save('simplify', '  说人话  ');
    expect(await store.load('simplify'), '说人话');
  });

  test('未知 id 返回空串，不抛异常', () async {
    expect(await store.load('no-such-prompt'), '');
  });
}
