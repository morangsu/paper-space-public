import 'dart:convert';

import 'package:csv/csv.dart';

import '../cards/dedupe.dart';
import 'models.dart';

/// CSV 约定（§6.3）：UTF-8（兼容 BOM）、分隔符默认逗号可切制表符、RFC 4180 引号、
/// CRLF/LF、首行列名映射（缺列报错）。
ParsedImport parseCsvBytes(List<int> bytes) {
  var text = utf8.decode(bytes, allowMalformed: true);
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  if (text.trim().isEmpty) {
    return const ParsedImport(
      format: 'csv',
      total: 0,
      accepted: [],
      skipped: [],
      warnings: ['文件为空'],
    );
  }

  final firstLine = text.split(RegExp(r'\r?\n')).first;
  final delimiter = (!firstLine.contains(',') && firstLine.contains('\t')) ? '\t' : ',';

  final rows = CsvDecoder(
    fieldDelimiter: delimiter,
    dynamicTyping: false,
    skipEmptyLines: true,
  ).convert(text);

  final warnings = <String>[];
  if (rows.isEmpty) {
    return const ParsedImport(format: 'csv', total: 0, accepted: [], skipped: [], warnings: ['没有数据行']);
  }

  final header = rows.first.map((cell) => '${cell ?? ''}'.trim().toLowerCase()).toList();
  int frontCol = _indexOf(header, const ['front', 'question', '正面', '问题', '题目']);
  int backCol = _indexOf(header, const ['back', 'answer', '背面', '答案']);
  var start = 1;
  if (frontCol < 0 || backCol < 0) {
    frontCol = 0;
    backCol = 1;
    start = 0;
    warnings.add('未识别到 front/back 表头，按前两列导入');
  }

  final accepted = <ImportRow>[];
  final skipped = <ImportSkip>[];
  var total = 0;
  for (var i = start; i < rows.length; i++) {
    final row = rows[i];
    if (frontCol >= row.length || backCol >= row.length) {
      skipped.add(ImportSkip(index: i + 1, reason: ImportSkipReason.invalid, detail: '列数不足'));
      continue;
    }
    total++;
    final front = '${row[frontCol] ?? ''}'.trim();
    final back = '${row[backCol] ?? ''}'.trim();
    if (front.isEmpty || back.isEmpty) {
      skipped.add(ImportSkip(index: i + 1, reason: ImportSkipReason.invalid, detail: '正反面为空'));
    } else if (containsMediaReference(front) || containsMediaReference(back)) {
      skipped.add(ImportSkip(index: i + 1, reason: ImportSkipReason.media));
    } else {
      accepted.add(ImportRow(index: i + 1, front: front, back: back));
    }
  }

  return ParsedImport(
    format: 'csv',
    total: total,
    accepted: accepted,
    skipped: skipped,
    warnings: warnings,
  );
}

int _indexOf(List<String> header, List<String> candidates) {
  for (final candidate in candidates) {
    final at = header.indexOf(candidate);
    if (at >= 0) return at;
  }
  return -1;
}
