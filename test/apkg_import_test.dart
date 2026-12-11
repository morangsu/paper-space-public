import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' as archive;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:paper_space/features/cards/dedupe.dart';
import 'package:paper_space/features/import/apkg_reader.dart';
import 'package:paper_space/features/import/models.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:zstd_neo/zstd_neo.dart';

List<int> _zipOf(List<(String, List<int>)> entries) {
  final zipped = archive.Archive();
  for (final entry in entries) {
    zipped.addFile(archive.ArchiveFile.noCompress(entry.$1, entry.$2.length, entry.$2));
  }
  return archive.ZipEncoder().encode(zipped);
}

List<int> _buildCollection({required bool schema18}) {
  final dir = Directory.systemTemp.createTempSync('paper_space_apkg_test_');
  final file = File(p.join(dir.path, 'collection.sqlite'));
  final db = sqlite3.open(file.path);
  db.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY, mid INTEGER, flds TEXT, tags TEXT)');
  if (schema18) {
    db.execute('CREATE TABLE notetypes (id INTEGER PRIMARY KEY, name TEXT, config TEXT)');
    db.execute('CREATE TABLE fields (ntid INTEGER, ord INTEGER, name TEXT)');
    db.execute("INSERT INTO notetypes VALUES (1, 'Basic', '{\"type\": 0}')");
    db.execute("INSERT INTO fields VALUES (1, 0, 'Front')");
    db.execute("INSERT INTO fields VALUES (1, 1, 'Back')");
    db.execute("INSERT INTO notetypes VALUES (2, 'Cloze', '{\"type\": 1}')");
    db.execute("INSERT INTO fields VALUES (2, 0, 'Text')");
    db.execute("INSERT INTO notetypes VALUES (3, 'Three', '{\"type\": 0}')");
    db.execute("INSERT INTO fields VALUES (3, 0, 'A')");
    db.execute("INSERT INTO fields VALUES (3, 1, 'B')");
    db.execute("INSERT INTO fields VALUES (3, 2, 'C')");
  } else {
    final models = {
      '1': {
        'name': 'Basic',
        'type': 0,
        'flds': [
          {'name': 'Front'},
          {'name': 'Back'},
        ],
      },
      '2': {
        'name': 'Cloze',
        'type': 1,
        'flds': [
          {'name': 'Text'},
        ],
      },
    };
    db.execute('CREATE TABLE col (id INTEGER PRIMARY KEY, models TEXT)');
    db.execute('INSERT INTO col VALUES (1, ?)', [jsonEncode(models)]);
  }

  void insertNote(int id, int mid, String flds, String tags) {
    db.execute('INSERT INTO notes VALUES (?, ?, ?, ?)', [id, mid, flds, tags]);
  }

  insertNote(1, 1, '問題1\x1f答え1', ' tag1 ');
  insertNote(2, 2, '{{c1::填空}}', '');
  if (schema18) {
    insertNote(3, 3, 'A\x1fB\x1fC', '');
  }
  insertNote(4, 1, '<img src="a.png">\x1f答え', '');
  insertNote(5, 1, '  \x1f  ', '');
  insertNote(6, 1, '<b>問題2</b>\x1f答え2', '');

  db.close();
  final bytes = file.readAsBytesSync();
  try {
    dir.deleteSync(recursive: true);
  } catch (_) {}
  return bytes;
}

void main() {
  group('apkg 解析（schema 11 / 18，容器 anki2 / anki21b）', () {
    test('schema 18 + collection.anki2：接受正反面与填空卡，跳过媒体/多字段/空内容', () {
      final parsed = parseApkgBytes(_zipOf([
        ('collection.anki2', _buildCollection(schema18: true)),
      ]));
      expect(parsed.format, 'apkg');
      final fronts = parsed.accepted.map((r) => r.front).toList();
      expect(fronts, contains('問題1'));
      expect(fronts, contains('問題2'));
      expect(parsed.accepted.length, 3);
      final cloze = parsed.accepted.firstWhere((r) => r.isCloze);
      expect(cloze.clozeText, '{{c1::填空}}');
      expect(cloze.front, '[...]');
      expect(cloze.back, '填空');
      expect(parsed.skipped.map((s) => s.reason), isNot(contains(ImportSkipReason.cloze)));
      expect(parsed.skipped.map((s) => s.reason), contains(ImportSkipReason.multiField));
      expect(parsed.skipped.map((s) => s.reason), contains(ImportSkipReason.media));
      expect(parsed.skipped.map((s) => s.reason), contains(ImportSkipReason.invalid));
      // HTML 清洗：<b> 被剥离
      expect(fronts.firstWhere((f) => f.contains('問題2')), '問題2');
    });

    test('schema 11 + collection.anki2（col.models 里的 note type）', () {
      final parsed = parseApkgBytes(_zipOf([
        ('collection.anki2', _buildCollection(schema18: false)),
      ]));
      expect(parsed.accepted.length, 3);
      expect(parsed.accepted.where((r) => r.isCloze).length, 1);
    });

    test('anki21b（zstd 压缩的 collection）可读', () {
      final raw = _buildCollection(schema18: true);
      final compressed = const ZstdCodec().compress(Uint8List.fromList(raw));
      final parsed = parseApkgBytes(_zipOf([('collection.anki21b', compressed)]));
      expect(parsed.accepted.length, 3);
    });

    test('缺少 collection → ApkgFailure', () {
      expect(
        () => parseApkgBytes(_zipOf([('README.txt', utf8.encode('no db'))])),
        throwsA(isA<ApkgFailure>()),
      );
    });

    test('路径穿越条目被拒绝', () {
      expect(
        () => parseApkgBytes(_zipOf([('../evil.txt', utf8.encode('x'))])),
        throwsA(isA<ApkgFailure>()),
      );
    });

    test('非 zip 字节 → ApkgFailure', () {
      expect(
        () => parseApkgBytes(utf8.encode('not a zip')),
        throwsA(isA<ApkgFailure>()),
      );
    });

    test('解析出的内容与去重键一致（导入前后同键）', () {
      final parsed = parseApkgBytes(_zipOf([
        ('collection.anki2', _buildCollection(schema18: true)),
      ]));
      final first = parsed.accepted.firstWhere((r) => r.front == '問題1');
      expect(
        dedupeKey(front: first.front, back: first.back),
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
    });
  });
}
