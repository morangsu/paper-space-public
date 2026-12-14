import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' hide ZstdCodec;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:zstd_neo/zstd_neo.dart';

import '../cards/cloze.dart';
import '../cards/dedupe.dart';
import 'models.dart';

/// 解压与解析上限（§6.3 / §12）：解压总量 ≤200MB、单条目 ≤50MB。
const int maxTotalUncompressedBytes = 200 * 1024 * 1024;
const int maxEntryBytes = 50 * 1024 * 1024;

class ApkgFailure implements Exception {
  const ApkgFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 纯计算入口：只在后台 isolate 里跑，不碰数据库与 Flutter。
ParsedImport parseApkgBytes(List<int> rawBytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(rawBytes);
  } catch (e) {
    throw ApkgFailure('不是有效的 apkg（zip 解析失败）：$e');
  }

  final entries = <String, ArchiveFile>{};
  var totalUncompressed = 0;
  for (final file in archive.files) {
    if (!file.isFile) continue;
    final name = file.name.replaceAll('\\', '/');
    if (name.contains('..')) {
      throw const ApkgFailure('包含非法路径（路径穿越），已拒绝');
    }
    if (file.size > maxEntryBytes) {
      throw ApkgFailure('条目 $name 超过 50MB 上限');
    }
    totalUncompressed += file.size;
    if (totalUncompressed > maxTotalUncompressedBytes) {
      throw const ApkgFailure('解压总量超过 200MB 上限，已中止');
    }
    entries[name] = file;
  }

  ArchiveFile? collectionEntry;
  String container = '';
  for (final candidate in const ['collection.anki21b', 'collection.anki21', 'collection.anki2']) {
    final entry = entries[candidate];
    if (entry != null) {
      collectionEntry = entry;
      container = candidate;
      break;
    }
  }
  if (collectionEntry == null) {
    throw const ApkgFailure('包里找不到 collection（anki2/anki21/anki21b）');
  }

  var dbBytes = collectionEntry.readBytes();
  if (dbBytes == null || dbBytes.isEmpty) {
    throw const ApkgFailure('collection 内容为空');
  }
  if (container == 'collection.anki21b') {
    try {
      dbBytes = const ZstdCodec(maxOutputSize: maxEntryBytes).decompress(dbBytes);
    } catch (e) {
      throw ApkgFailure('anki21b 的 zstd 解压失败：$e');
    }
  }

  final tempDir = Directory.systemTemp.createTempSync('paper_space_apkg_');
  final dbFile = File(p.join(tempDir.path, 'collection.sqlite'));
  try {
    dbFile.writeAsBytesSync(dbBytes);
    final db = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
    try {
      return _readCollection(db, container);
    } finally {
      db.close();
    }
  } finally {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {
      // 清理失败不影响结果
    }
  }
}

ParsedImport _readCollection(Database db, String container) {
  final hasNoteTypes = db
      .select("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'notetypes'")
      .isNotEmpty;

  final models = <int, _ModelInfo>{};
  if (hasNoteTypes) {
    final rows = db.select('SELECT id, name, config FROM notetypes');
    final fields = db.select('SELECT ntid, ord, name FROM fields ORDER BY ntid, ord');
    final fieldNames = <int, List<String>>{};
    for (final row in fields) {
      final ntid = row['ntid'] as int;
      (fieldNames[ntid] ??= []).add(row['name'] as String? ?? '');
    }
    for (final row in rows) {
      final id = row['id'] as int;
      final config = _tryDecodeJson(row['config'] as String?);
      models[id] = _ModelInfo(
        name: row['name'] as String? ?? '',
        type: (config?['type'] as num?)?.toInt() ?? 0,
        fields: fieldNames[id] ?? const [],
      );
    }
  } else {
    final colRows = db.select('SELECT models FROM col LIMIT 1');
    if (colRows.isEmpty) {
      throw const ApkgFailure('collection 缺少 col.models');
    }
    final decoded = _tryDecodeJson(colRows.first['models'] as String?);
    if (decoded == null) {
      throw const ApkgFailure('col.models 解析失败');
    }
    decoded.forEach((key, value) {
      if (value is! Map) return;
      final id = int.tryParse(key);
      if (id == null) return;
      final fieldsRaw = value['flds'];
      final fieldNames = <String>[];
      if (fieldsRaw is List) {
        for (final field in fieldsRaw) {
          if (field is Map) fieldNames.add(field['name'] as String? ?? '');
        }
      }
      models[id] = _ModelInfo(
        name: value['name'] as String? ?? '',
        type: (value['type'] as num?)?.toInt() ?? 0,
        fields: fieldNames,
      );
    });
  }

  final notes = db.select('SELECT id, mid, flds, tags FROM notes');
  final accepted = <ImportRow>[];
  final skipped = <ImportSkip>[];
  final warnings = <String>[];
  var total = 0;
  var index = 0;
  // 含媒体引用的卡被跳过时计数，最后如实告诉用户跳了多少张。
  var mediaRefs = 0;

  for (final note in notes) {
    index++;
    final mid = note['mid'] as int?;
    final model = mid == null ? null : models[mid];
    final rawFields = (note['flds'] as String? ?? '').split('\x1f');
    if (model == null) {
      skipped.add(ImportSkip(index: index, reason: ImportSkipReason.unsupportedType, detail: '未知卡片类型'));
      continue;
    }
    if (model.type == 1) {
      // 填空：Anki cloze 模型只有「Text」一列；HTML 清洗后再解析挖空标记。
      total++;
      final raw = rawFields.isNotEmpty ? rawFields[0] : '';
      if (containsMediaReference(raw)) {
        mediaRefs++;
        skipped.add(ImportSkip(index: index, reason: ImportSkipReason.media));
        continue;
      }
      final text = stripHtml(raw).trim();
      if (text.isEmpty) {
        skipped.add(ImportSkip(index: index, reason: ImportSkipReason.invalid, detail: '填空文本为空'));
        continue;
      }
      try {
        final template = ClozeTemplate.parse(text);
        accepted.add(ImportRow(
          index: index,
          front: template.render(targetOrd: template.ords.first),
          back: template.fullText,
          clozeText: text,
        ));
      } on ClozeParseException catch (e) {
        skipped.add(ImportSkip(
          index: index,
          reason: ImportSkipReason.invalid,
          detail: '填空格式不支持：${e.message}',
        ));
      }
      continue;
    }
    if (model.fields.length != 2) {
      total++;
      skipped.add(ImportSkip(
        index: index,
        reason: ImportSkipReason.multiField,
        detail: '${model.name}（${model.fields.length} 字段）',
      ));
      continue;
    }
    total++;
    final frontRaw = rawFields.isNotEmpty ? rawFields[0] : '';
    final backRaw = rawFields.length > 1 ? rawFields[1] : '';
    if (containsMediaReference(frontRaw) || containsMediaReference(backRaw)) {
      mediaRefs++;
      skipped.add(ImportSkip(index: index, reason: ImportSkipReason.media));
      continue;
    }
    final front = stripHtml(frontRaw).trim();
    final back = stripHtml(backRaw).trim();
    if (front.isEmpty || back.isEmpty) {
      skipped.add(ImportSkip(index: index, reason: ImportSkipReason.invalid, detail: '正反面为空'));
      continue;
    }
    accepted.add(ImportRow(index: index, front: front, back: back));
  }

  warnings.add('不导入媒体文件（图片/音频）与复习历史');
  warnings.add('容器：$container；卡片类型映射：正反面 + 填空');
  if (mediaRefs > 0) warnings.add('跳过 $mediaRefs 张含媒体引用的卡（v3.2 再支持）');

  return ParsedImport(
    format: 'apkg',
    total: total,
    accepted: accepted,
    skipped: skipped,
    warnings: warnings,
  );
}

Map<String, dynamic>? _tryDecodeJson(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

class _ModelInfo {
  const _ModelInfo({required this.name, required this.type, required this.fields});

  final String name;
  final int type;
  final List<String> fields;
}
