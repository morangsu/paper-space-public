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
