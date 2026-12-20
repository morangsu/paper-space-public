import 'dart:convert';

import 'practice_models.dart';

/// 把题库导出成可再次导入的外部 JSON（与 docs/刷题模块-题库格式.md 一致）。
String buildPracticeBankJson(PracticeBank bank) {
  final map = <String, dynamic>{
    'title': bank.title,
    'source': bank.source,
    'questions': [for (final q in bank.questions) _questionToExternal(q)],
  };
  return const JsonEncoder.withIndent('  ').convert(map);
}

Map<String, dynamic> _questionToExternal(PracticeQuestion q) {
  final map = <String, dynamic>{
    'id': q.id,
    'chapter': q.chapter,
    'type': q.type.wire,
    'stem': q.stem,
    'maxScore': q.maxScore,
    'explanation': q.explanation,
  };
  if (q.images.isNotEmpty) map['images'] = q.images;
  switch (q.type) {
    case PracticeQuestionType.single:
    case PracticeQuestionType.multiple:
      map['options'] = q.options;
      final sorted = q.correctOptions.toList()..sort();
      map['answer'] = sorted.map(_letter).join();
    case PracticeQuestionType.judge:
      map['answer'] = q.judgeAnswer == true ? '对' : '错';
    case PracticeQuestionType.fill:
      map['answers'] = q.blanks;
    case PracticeQuestionType.subjective:
      map['referenceAnswer'] = q.referenceAnswer;
      map['scoringPoints'] = q.scoringPoints;
  }
  return map;
}

String _letter(int index) =>
    String.fromCharCode('A'.codeUnitAt(0) + index);

/// 完整刷题数据备份（题库 + 统计 + 当前断点 + 推理强度）。
String buildPracticeBackupJson(PracticeData data) =>
    const JsonEncoder.withIndent('  ').convert(data.toJson());

/// 解析刷题备份，拒绝明显不是备份的 JSON。
PracticeData parsePracticeBackupJson(String text) {
  var raw = text;
  if (raw.startsWith('\uFEFF')) raw = raw.substring(1);
  final dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException catch (e) {
    throw FormatException('不是合法 JSON：${e.message}');
  }
  if (decoded is! Map) {
    throw const FormatException('刷题备份顶层必须是 JSON 对象');
  }
  final map = Map<String, dynamic>.from(decoded);
  if (map['banks'] is! List || map['formatVersion'] is! num) {
    throw const FormatException('这不是刷题备份文件（缺少 banks/formatVersion）');
  }
  return PracticeData.fromJson(map);
}

/// 生成可直接在浏览器打印 / 另存为 PDF 的 HTML 练习卷。
///
/// 不依赖网络字体：CSS 使用系统中文黑体（Noto Sans CJK SC / 微软雅黑 /
/// 苹方），浏览器打印时会自动使用本机字体，避免在安装包里塞大型中文字体。
String buildPracticePrintHtml(
  PracticeBank bank, {
  bool includeAnswers = false,
}) {
  final b = StringBuffer();
  final title = _escapeHtml(bank.title);
  b
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html lang="zh-CN">')
    ..writeln('<head>')
    ..writeln('<meta charset="utf-8">')
    ..writeln('<meta name="viewport" content="width=device-width, initial-scale=1">')
    ..writeln('<title>$title${includeAnswers ? '（含答案解析）' : '（练习卷）'}</title>')
    ..writeln('<style>')
    ..writeln('@page { size: A4; margin: 14mm 12mm; }')
    ..writeln('body { font-family: Noto Sans CJK SC, Microsoft YaHei, PingFang SC, Hiragino Sans GB, sans-serif; color: #1f2328; font-size: 12pt; line-height: 1.75; max-width: 820px; margin: 0 auto; padding: 16px; }')
    ..writeln('h1 { font-size: 20pt; margin: 0 0 6px; }')
    ..writeln('.meta { color: #57606a; font-size: 10.5pt; margin: 2px 0; }')
    ..writeln('.fill-line { margin: 18px 0 4px; }')
    ..writeln('.question { margin: 18px 0 0; break-inside: avoid; }')
    ..writeln('.qhead { color: #57606a; font-size: 10.5pt; margin-bottom: 4px; }')
    ..writeln('.num { font-weight: 700; color: #1f2328; }')
    ..writeln('.stem { white-space: normal; word-break: break-word; }')
    ..writeln('.option { margin: 2px 0 2px 1.6em; }')
    ..writeln('.images img { max-width: 100%; max-height: 360px; display: block; margin: 8px 0; }')
    ..writeln('.answer-box { margin: 8px 0 0 1.2em; padding: 8px 10px; border-left: 3px solid #2f6f4f; background: #f3f8f5; break-inside: avoid; }')
    ..writeln('.answer-label { font-weight: 700; color: #2f6f4f; }')
    ..writeln('.explanation { color: #444c56; }')
    ..writeln('.answer-lines { margin: 4px 0 0 1.6em; white-space: pre-wrap; color: #57606a; }')
    ..writeln('@media print { body { padding: 0; } }')
    ..writeln('</style>')
    ..writeln('</head>')
    ..writeln('<body>')
    ..writeln('<h1>${_escapeHtml(bank.title)}${includeAnswers ? '（含答案解析）' : ''}</h1>')
    ..writeln('<p class="meta">共 ${bank.questions.length} 题 · ${bank.chapterList.length} 个章节${bank.source.trim().isEmpty ? '' : ' · 来源：${_escapeHtml(bank.source.trim())}'}</p>')
    ..writeln('<p class="meta">姓名：____________　日期：____________　得分：________</p>')
    ..writeln('<div class="fill-line"></div>');
  for (var i = 0; i < bank.questions.length; i++) {
    final q = bank.questions[i];
    b.writeln('<div class="question">');
    b.writeln(
      '<div class="qhead"><span class="num">${i + 1}.</span> '
      '[${_escapeHtml(q.typeLabel)}] ${_escapeHtml(q.chapter)}'
      '${q.isObjective ? '' : ' · 满分 ${_formatScore(q.maxScore)} 分'}</div>',
    );
    b.writeln('<div class="stem">${_htmlLines(q.stem)}</div>');
    if (q.images.isNotEmpty) {
      b.writeln('<div class="images">');
      for (final image in q.images) {
        final src = _htmlImageSrc(image);
        if (src != null) {
          b.writeln('<img src="$src" alt="题目图片">');
        }
      }
      b.writeln('</div>');
    }
    if (q.options.isNotEmpty) {
      for (var j = 0; j < q.options.length; j++) {
        b.writeln(
          '<div class="option">${String.fromCharCode(65 + j)}. '
          '${_escapeHtml(q.options[j])}</div>',
        );
      }
    }
    if (q.type == PracticeQuestionType.fill) {
      b.writeln('<div class="answer-lines">填空作答：</div>');
      for (var j = 0; j < q.blanks.length; j++) {
        b.writeln('<div class="answer-lines">第 ${j + 1} 空：____________________</div>');
      }
    }
    if (!q.isObjective) {
      b.writeln('<div class="answer-lines">作答：</div>');
      b.writeln('<div class="answer-lines">________________________________________________________</div>');
      b.writeln('<div class="answer-lines">________________________________________________________</div>');
    }
    if (includeAnswers) {
      b.writeln('<div class="answer-box">');
      b.writeln(
        '<div><span class="answer-label">答案：</span>'
        '${_htmlLines(q.correctAnswerDisplay)}</div>',
      );
      if (q.scoringPoints.isNotEmpty) {
        b.writeln('<div><span class="answer-label">评分要点：</span></div>');
        for (var j = 0; j < q.scoringPoints.length; j++) {
          b.writeln('<div>${j + 1}. ${_escapeHtml(q.scoringPoints[j])}</div>');
        }
      }
      if (q.explanation.trim().isNotEmpty) {
        b.writeln(
          '<div class="explanation"><span class="answer-label">解析：</span>'
          '${_htmlLines(q.explanation)}</div>',
        );
      }
      b.writeln('</div>');
    }
    b.writeln('</div>');
  }
  b
    ..writeln('</body>')
    ..writeln('</html>');
  return b.toString();
}

String _formatScore(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

String _htmlLines(String value) => _escapeHtml(value).replaceAll('\n', '<br>');

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String? _htmlImageSrc(String value) {
  final image = value.trim();
  if (image.isEmpty) return null;
  const allowedPrefixes = {
    'data:image/png;base64',
    'data:image/jpeg;base64',
    'data:image/jpg;base64',
    'data:image/gif;base64',
    'data:image/webp;base64',
  };
  if (image.startsWith('data:image/')) {
    final comma = image.indexOf(',');
    if (comma <= 0) return null;
    final header = image.substring(0, comma).trim().toLowerCase();
    if (!allowedPrefixes.contains(header)) return null;
    final payload = image.substring(comma + 1).replaceAll(RegExp(r'\s+'), '');
    if (!_looksLikeImageBase64(payload)) return null;
    return _escapeHtml('$header,$payload');
  }
  if (!_looksLikeImageBase64(image)) return null;
  final mime = image.startsWith('/9j/')
      ? 'image/jpeg'
      : image.startsWith('R0lGOD')
      ? 'image/gif'
      : image.startsWith('UklGR')
      ? 'image/webp'
      : 'image/png';
  return _escapeHtml('data:$mime;base64,$image');
}

bool _looksLikeImageBase64(String input) {
  if (input.isEmpty || !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(input)) {
    return false;
  }
  final remainder = input.length % 4;
  if (remainder == 1) return false;
  final padded = remainder == 0 ? input : input + '=' * (4 - remainder);
  try {
    base64Decode(padded);
    return true;
  } on FormatException {
    return false;
  }
}
