import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' hide ZstdCodec;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:paper_space/features/cards/media_store.dart';
import 'package:paper_space/features/settings/backup_bundle.dart';

/// v3.1.1 备份格式 4：zip 包 + 图片。
///
/// 关键不变量：
/// 1. 包内 data.json 的结构与 format 3 相同（图片字段仍是 `media:<name>`）
/// 2. 旧包（纯 JSON）仍能被 parseBundleBytes 读出来
/// 3. 图片按原文件名落回 media/ 后，原来的引用立刻能解析
void main() {
  late Directory tmp;
  late MediaStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('bundle_test');
    store = MediaStore(root: tmp);
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Map<String, dynamic> payload() => <String, dynamic>{
    'format': 'paper_space.backup',
    'format_version': 4,
    'schema_version': 6,
    'cards': [
      {'id': 1, 'fields_json': '{"pic":"media:abc.png"}'},
    ],
  };

  test('打包再解包：json 与图片都还原', () {
    final bundle = BackupBundle(
      json: payload(),
      media: {
        'abc.png': Uint8List.fromList(const [1, 2, 3]),
        'def.jpg': Uint8List.fromList(const [9, 9]),
      },
    );
    final bytes = buildBundleBytes(bundle);
    final parsed = parseBundleBytes(bytes);

    expect(parsed.json['format_version'], 4);
    expect((parsed.json['cards'] as List).length, 1);
    expect(parsed.media.keys.toSet(), {'abc.png', 'def.jpg'});
    expect(parsed.media['abc.png'], [1, 2, 3]);
  });

  test('旧包（纯 JSON 字节）仍能读，media 为空', () {
    final raw = Uint8List.fromList(utf8.encode(jsonEncode(payload())));
    final parsed = parseBundleBytes(raw);
    expect(parsed.json['schema_version'], 6);
    expect(parsed.mediaCount, 0);
  });

  test('zip 里没有 data.json 时报错，而不是静默返回空库', () {
    // 手工拼一个只有图片、没有 data.json 的包。
    final archive = Archive();
    final bytes = utf8.encode(jsonEncode(const {'format': 'paper_space.bundle'}));
    archive.addFile(ArchiveFile('manifest.txt', bytes.length, bytes));
    final png = Uint8List.fromList(kPngBytes);
    archive.addFile(ArchiveFile('media/a.png', png.length, png));
    final broken = Uint8List.fromList(ZipEncoder().encode(archive));

    expect(
      () => parseBundleBytes(broken),
      throwsA(isA<FormatException>()),
    );
  });

  test('路径穿越的条目被拒绝', () {
    final archive = Archive();
    final data = utf8.encode(jsonEncode(const {'format': 'paper_space.backup'}));
    archive.addFile(ArchiveFile('data.json', data.length, data));
    final evil = Uint8List.fromList(const [1, 2, 3]);
    archive.addFile(ArchiveFile('media/../evil.png', evil.length, evil));
    final raw = Uint8List.fromList(ZipEncoder().encode(archive));

    expect(() => parseBundleBytes(raw), throwsA(isA<FormatException>()));
  });

  test('图片落盘后原引用可解析（恢复闭环）', () async {
    final bundle = BackupBundle(
      json: payload(),
      media: {'abc.png': Uint8List.fromList(kPngBytes)},
    );
    final parsed = parseBundleBytes(buildBundleBytes(bundle));

    expect(await store.resolve('media:abc.png'), isNull, reason: '还没落盘');
    for (final entry in parsed.media.entries) {
      await store.writeNamed(entry.key, entry.value);
    }
    final file = await store.resolve('media:abc.png');
    expect(file, isNotNull);
    expect(await file!.readAsBytes(), kPngBytes);
  });

  test('导出的真实文件可被重新读回', () async {
    final bytes = buildBundleBytes(
      BackupBundle(json: payload(), media: {'a.png': Uint8List.fromList(const [7])}),
    );
    final file = File(p.join(tmp.path, 'x$backupBundleExtension'));
    await file.writeAsBytes(bytes, flush: true);

    final parsed = parseBundleBytes(await file.readAsBytes());
    expect(parsed.media['a.png'], [7]);
  });
}

/// 1×1 PNG。
const kPngBytes = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
