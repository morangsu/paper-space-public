import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:paper_space/features/cards/media_store.dart';

/// v3.1.1：媒体文件落盘。
///
/// 关键不变量：库里的字段只存**相对引用**，绝不存绝对路径。
void main() {
  late Directory tmp;
  late MediaStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('media_test');
    store = MediaStore(root: tmp);
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<File> mkSource(String name, List<int> bytes) async {
    final f = File(p.join(tmp.path, name));
    await f.writeAsBytes(bytes);
    return f;
  }

  test('导入返回 media: 前缀的相对引用', () async {
    final src = await mkSource('a.png', [1, 2, 3, 4]);
    final ref = await store.import(src.path);

    expect(MediaStore.isMediaRef(ref), isTrue);
    expect(ref.startsWith('media:'), isTrue);
    expect(ref, isNot(contains(tmp.path)), reason: '绝不能存绝对路径');
    expect(p.isAbsolute(MediaStore.refToName(ref)!), isFalse);
  });

  test('源文件被删掉后，导入的副本仍在（复制而非移动）', () async {
    final src = await mkSource('b.png', [9, 9, 9]);
    final ref = await store.import(src.path);
    await src.delete();

    final resolved = await store.resolve(ref);
    expect(resolved, isNotNull);
    expect(await resolved!.readAsBytes(), [9, 9, 9]);
  });

  test('同一张图重复导入只存一份', () async {
    final a = await mkSource('c1.png', [7, 7, 7, 7]);
    final b = await mkSource('c2.png', [7, 7, 7, 7]);
    final ref1 = await store.import(a.path);
    final ref2 = await store.import(b.path);

    expect(ref1, ref2, reason: '按内容 hash 命名，同图同 ref');
    expect(await store.listNames(), hasLength(1));
  });

  test('不同内容得到不同引用', () async {
    final a = await mkSource('d1.png', [1, 1]);
    final b = await mkSource('d2.png', [2, 2]);
    expect(await store.import(a.path), isNot(await store.import(b.path)));
  });

  test('文件缺失时 resolve 返回 null（渲染层显示失败态）', () async {
    expect(await store.resolve('media:not-there.png'), isNull);
    expect(await store.resolve('不是引用'), isNull);
  });

  test('删除后 resolve 为 null', () async {
    final src = await mkSource('e.png', [5, 5]);
    final ref = await store.import(src.path);
    expect(await store.resolve(ref), isNotNull);

    await store.delete(ref);
    expect(await store.resolve(ref), isNull);
  });

  test('扩展名保留', () async {
    final src = await mkSource('f.webp', [3, 3]);
    final ref = await store.import(src.path);
    expect(ref.endsWith('.webp'), isTrue);
  });

  test('拒绝路径穿越的 media 引用（读/删/写都不能逃出 media 目录）', () async {
    final outside = File(p.join(tmp.path, 'secret.txt'));
    await outside.writeAsString('keep');

    expect(MediaStore.refToName('media:../secret.txt'), isNull);
    expect(MediaStore.refToName('media:/etc/passwd'), isNull);
    expect(MediaStore.refToName('media:a/b.png'), isNull);
    expect(MediaStore.refToName('media:..\\secret.txt'), isNull);
    expect(await store.resolve('media:../secret.txt'), isNull);

    await store.delete('media:../secret.txt');
    expect(await outside.exists(), isTrue);
    expect(await outside.readAsString(), 'keep');

    await store.writeNamed('../evil.txt', [1, 2]);
    expect(await File(p.join(tmp.path, 'evil.txt')).exists(), isFalse);
  });
}
