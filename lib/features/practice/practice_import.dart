import 'dart:convert';

import 'practice_models.dart';

/// 题库导入错误：消息直接展示给用户，不包含底层堆栈或凭据。
class PracticeImportException implements Exception {
  const PracticeImportException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 外部入口（系统分享/文件关联）带进来的题库内容：文件路径或纯文本。
class PracticeImportSource {
  const PracticeImportSource.file(
    this.path, {
    this.displayName,
    this.temporary = false,
  }) : text = null;

  const PracticeImportSource.text(this.text, {this.displayName})
      : path = null,
        temporary = false;

  final String? path;
  final String? text;
  final String? displayName;

  /// 原生写入缓存的临时分享文件；读取后删除。
  final bool temporary;
}

class PracticeImportResult {
  const PracticeImportResult({
    required this.title,
    required this.source,
    required this.questions,
    this.warnings = const [],
  });

  final String title;
  final String source;
  final List<PracticeQuestion> questions;
  final List<String> warnings;

  int get questionCount => questions.length;
  int get chapterCount =>
      questions.map((q) => q.chapter).toSet().length;

  PracticeImportResult copyWith({
    String? title,
    String? source,
    List<PracticeQuestion>? questions,
    List<String>? warnings,
  }) => PracticeImportResult(
    title: title ?? this.title,
    source: source ?? this.source,
    questions: questions ?? this.questions,
    warnings: warnings ?? this.warnings,
  );
}

/// 解析外部题库 JSON。格式见 docs/刷题模块-题库格式.md。
PracticeImportResult parsePracticeBankJson(
  String jsonText, {
  String fallbackTitle = '未命名题库',
}) {
  var text = jsonText;
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException catch (e) {
    throw PracticeImportException('不是合法 JSON：${e.message}');
  }
  if (decoded is! Map) {
    throw const PracticeImportException('题库文件顶层必须是一个 JSON 对象');
  }
  final root = Map<String, dynamic>.from(decoded);
  final rawQuestions = root['questions'] ?? root['items'];
  if (rawQuestions is! List || rawQuestions.isEmpty) {
    throw const PracticeImportException('questions 必须是非空数组');
  }
  final title = _str(root['title'] ?? root['bank'] ?? root['name']).trim();
  final source =
      _str(root['source'] ?? root['description'] ?? root['from']).trim();
  final warnings = <String>[];
  final questions = <PracticeQuestion>[];
  final usedIds = <String>{};
  for (var i = 0; i < rawQuestions.length; i++) {
    final raw = rawQuestions[i];
    if (raw is! Map) {
      throw PracticeImportException('第 ${i + 1} 题不是 JSON 对象');
    }
    var question = _parseQuestion(
      Map<String, dynamic>.from(raw),
      index: i + 1,
      warnings: warnings,
    );
    var id = question.id;
    var suffix = 2;
    while (!usedIds.add(id)) {
      id = '${question.id}_$suffix';
      suffix++;
    }
    if (id != question.id) {
      warnings.add('第 ${i + 1} 题 id 重复，已改为 $id');
      question = question.copyWith(id: id);
    }
    questions.add(question);
  }
  return PracticeImportResult(
    title: title.isEmpty ? fallbackTitle : title,
    source: source,
    questions: questions,
    warnings: warnings,
  );
}

PracticeQuestion _parseQuestion(
  Map<String, dynamic> raw, {
  required int index,
  required List<String> warnings,
}) {
  final type = parsePracticeQuestionType(
    raw['type'] ?? raw['questionType'] ?? raw['kind'],
  );
  if (type == null) {
    throw PracticeImportException('第 $index 题缺少或无法识别 type');
  }
  final stem = _str(
    raw['stem'] ?? raw['question'] ?? raw['content'] ?? raw['title'],
  ).trim();
  if (stem.isEmpty) {
    throw PracticeImportException('第 $index 题 stem 为空');
  }
  final chapter = _str(
    raw['chapter'] ??
        raw['section'] ??
        raw['topic'] ??
        raw['part'] ??
        raw['category'] ??
        raw['章节'],
  ).trim();
  final explanation = _str(
    raw['explanation'] ?? raw['analysis'] ?? raw['parse'] ?? raw['解析'],
  ).trim();
  final id = _questionId(raw, index);
  final images = _parseImages(raw, index, warnings);
  final maxScore = _parseScore(
    raw['maxScore'] ?? raw['score'] ?? raw['points'] ?? raw['fullScore'],
    index,
    warnings,
  );

  final question = switch (type) {
    PracticeQuestionType.single || PracticeQuestionType.multiple =>
      _parseChoice(
        raw,
        index: index,
        id: id,
        chapter: chapter.isEmpty ? '未分类' : chapter,
        stem: stem,
        explanation: explanation,
        images: images,
        type: type,
      ),
    PracticeQuestionType.judge => PracticeQuestion(
      id: id,
      chapter: chapter.isEmpty ? '未分类' : chapter,
      type: type,
      stem: stem,
      judgeAnswer: _parseJudgeAnswer(raw, index),
      explanation: explanation,
      images: images,
      maxScore: maxScore,
    ),
    PracticeQuestionType.fill => PracticeQuestion(
      id: id,
      chapter: chapter.isEmpty ? '未分类' : chapter,
      type: type,
      stem: stem,
      blanks: _parseBlanks(raw, index),
      explanation: explanation,
      images: images,
      maxScore: maxScore,
    ),
    PracticeQuestionType.subjective => _parseSubjective(
      raw,
      index: index,
      id: id,
      chapter: chapter.isEmpty ? '未分类' : chapter,
      stem: stem,
      explanation: explanation,
      images: images,
      maxScore: maxScore,
    ),
  };
  return question;
}

String _questionId(Map<String, dynamic> raw, int index) {
  final rawId = raw['id'] ?? raw['questionId'] ?? raw['no'] ?? raw['number'];
  final id = _str(rawId).trim();
  return id.isEmpty ? 'q$index' : id;
}

PracticeQuestion _parseChoice(
  Map<String, dynamic> raw, {
  required int index,
  required String id,
  required String chapter,
  required String stem,
  required String explanation,
  required List<String> images,
  required PracticeQuestionType type,
}) {
  final rawOptions = raw['options'] ?? raw['choices'] ?? raw['选项'];
  if (rawOptions is! List || rawOptions.length < 2) {
    throw PracticeImportException('第 $index 题选择题需要至少 2 个 options');
  }
  final texts = <String>[];
  final keyToIndex = <String, int>{};
  for (var i = 0; i < rawOptions.length; i++) {
    final option = _parseOption(rawOptions[i], i);
    texts.add(option.text);
    keyToIndex.putIfAbsent(option.key, () => texts.length - 1);
  }
  final answerRaw = raw['answer'] ??
      raw['correctAnswer'] ??
      raw['correct'] ??
      raw['answers'] ??
      raw['参考答案'];
  final tokens = _answerTokens(answerRaw);
  if (tokens.isEmpty) {
    throw PracticeImportException('第 $index 题缺少答案');
  }
  final indices = <int>{};
  for (final token in tokens) {
    final idx = keyToIndex[token];
    if (idx == null) {
      throw PracticeImportException('第 $index 题答案 $token 不在选项中');
    }
    indices.add(idx);
  }
  if (type == PracticeQuestionType.single && indices.length != 1) {
    throw PracticeImportException('第 $index 题单选题只能有一个答案');
  }
  final sorted = indices.toList()..sort();
  return PracticeQuestion(
    id: id,
    chapter: chapter,
    type: type,
    stem: stem,
    options: texts,
    correctOptions: sorted,
    explanation: explanation,
    images: images,
  );
}

({String key, String text}) _parseOption(Object? raw, int index) {
  String? key;
  var text = '';
  if (raw is Map) {
    final map = Map<String, dynamic>.from(raw);
    key = _str(map['key'] ?? map['label'] ?? map['id'] ?? map['value']).trim();
    text = _str(map['text'] ?? map['content'] ?? map['value'] ?? map['label']).trim();
  } else {
    text = _str(raw).trim();
  }
  if (text.isEmpty) {
    text = key ?? '';
  }
  final match = RegExp(
    r'^\s*[\(（]?([A-Za-z])[\)）\.、．:：\s]\s*(.*)$',
    dotAll: true,
  ).firstMatch(text);
  if (match != null) {
    key = match.group(1);
    text = (match.group(2) ?? '').trim();
  }
  final letter = (key == null || key.isEmpty)
      ? String.fromCharCode('A'.codeUnitAt(0) + index)
      : key.toUpperCase();
  return (key: letter, text: text.isEmpty ? letter : text);
}

List<String> _answerTokens(Object? raw) {
  if (raw is String) {
    return RegExp(r'[A-Za-z]')
        .allMatches(raw)
        .map((m) => m.group(0)!.toUpperCase())
        .toList();
  }
  if (raw is List) {
    final out = <String>[];
    for (final item in raw) {
      out.addAll(_answerTokens(item));
    }
    return out;
  }
  return const [];
}

bool _parseJudgeAnswer(Map<String, dynamic> raw, int index) {
  final rawAnswer = raw['answer'] ??
      raw['correctAnswer'] ??
      raw['correct'] ??
      raw['answers'] ??
      raw['参考答案'];
  final value = rawAnswer is List && rawAnswer.isNotEmpty
      ? rawAnswer.first
      : rawAnswer;
  if (value is bool) return value;
  final text = _str(value).trim().toLowerCase();
  if (const {'对', '正确', 'true', 't', '√', '是', 'yes', 'a'}.contains(text)) {
    return true;
  }
  if (const {'错', '错误', 'false', 'f', '×', '否', 'no', 'b'}.contains(text)) {
    return false;
  }
  throw PracticeImportException('第 $index 题判断题答案无法识别：$text');
}

List<List<String>> _parseBlanks(Map<String, dynamic> raw, int index) {
  final rawBlanks = raw['blanks'] ?? raw['空白'];
  if (rawBlanks is List && rawBlanks.isNotEmpty) {
    final out = <List<String>>[];
    for (final item in rawBlanks) {
      final accepted = _acceptedAnswers(item);
      if (accepted.isEmpty) {
        throw PracticeImportException('第 $index 题有空的填空答案');
      }
      out.add(accepted);
    }
    return out;
  }
  final rawAnswers = raw['answers'] ?? raw['answer'] ?? raw['correctAnswer'];
  if (rawAnswers is List &&
      rawAnswers.isNotEmpty &&
      rawAnswers.every((e) => e is List)) {
    final out = <List<String>>[];
    for (final item in rawAnswers) {
      final accepted = _acceptedAnswers(item);
      if (accepted.isEmpty) {
        throw PracticeImportException('第 $index 题有空的填空答案');
      }
      out.add(accepted);
    }
    return out;
  }
  final accepted = _acceptedAnswers(rawAnswers);
  if (accepted.isEmpty) {
    throw PracticeImportException('第 $index 题缺少填空答案');
  }
  return [accepted];
}

List<String> _acceptedAnswers(Object? raw) {
  if (raw is List) {
    return [
      for (final item in raw)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  final text = _str(raw).trim();
  return text.isEmpty ? const [] : [text];
}

PracticeQuestion _parseSubjective(
  Map<String, dynamic> raw, {
  required int index,
  required String id,
  required String chapter,
  required String stem,
  required String explanation,
  required List<String> images,
  required double maxScore,
}) {
  final reference = _str(
    raw['referenceAnswer'] ??
        raw['standardAnswer'] ??
        raw['answer'] ??
        raw['参考答案'],
  ).trim();
  final rawPoints = raw['scoringPoints'] ??
      raw['rubric'] ??
      raw['gradingPoints'] ??
      raw['评分要点'];
  final points = <String>[];
  if (rawPoints is List) {
    points.addAll(rawPoints.map(_str).map((s) => s.trim()).where((s) => s.isNotEmpty));
  } else if (_str(rawPoints).trim().isNotEmpty) {
    points.add(_str(rawPoints).trim());
  }
  if (reference.isEmpty && points.isEmpty) {
    throw PracticeImportException('第 $index 题主观题需要 referenceAnswer 或 scoringPoints');
  }
  return PracticeQuestion(
    id: id,
    chapter: chapter,
    type: PracticeQuestionType.subjective,
    stem: stem,
    referenceAnswer: reference,
    scoringPoints: points,
    maxScore: maxScore,
    explanation: explanation,
    images: images,
  );
}

double _parseScore(Object? raw, int index, List<String> warnings) {
  if (raw == null) return 10;
  final value = raw is num ? raw.toDouble() : double.tryParse(_str(raw).trim());
  if (value == null || value <= 0) {
    warnings.add('第 $index 题 maxScore 无效，已按 10 分处理');
    return 10;
  }
  return value;
}

List<String> _parseImages(
  Map<String, dynamic> raw,
  int index,
  List<String> warnings,
) {
  const allowedDataPrefixes = {
    'data:image/png;base64',
    'data:image/jpeg;base64',
    'data:image/jpg;base64',
    'data:image/gif;base64',
    'data:image/webp;base64',
  };
  final rawImages = raw['images'] ?? raw['image'] ?? raw['图片'];
  final items = rawImages is List ? rawImages : (rawImages == null ? const [] : [rawImages]);
  final out = <String>[];
  for (final item in items) {
    var value = _str(item).trim();
    if (value.isEmpty) continue;
    if (value.startsWith('data:image/')) {
      final comma = value.indexOf(',');
      final header = comma >= 0
          ? value.substring(0, comma).trim().toLowerCase()
          : '';
      final payload = comma >= 0 ? value.substring(comma + 1) : '';
      if (comma < 0 ||
          !allowedDataPrefixes.contains(header) ||
          !_looksLikeBase64(payload)) {
        warnings.add('第 $index 题图片不是合法 base64，已忽略');
        continue;
      }
      out.add('$header,$payload');
      continue;
    }
    if (_looksLikeBase64(value)) {
      out.add(value);
    } else {
      warnings.add('第 $index 题图片不是合法 base64，已忽略');
    }
  }
  return out;
}

String _str(Object? value) => value == null ? '' : '$value';

bool _looksLikeBase64(String input) {
  final compact = input.replaceAll(RegExp(r'\s+'), '');
  if (compact.isEmpty) return false;
  if (!RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(compact)) return false;
  final remainder = compact.length % 4;
  if (remainder == 1) return false;
  final padded = remainder == 0
      ? compact
      : compact + ('=' * (4 - remainder));
  try {
    base64Decode(padded);
    return true;
  } catch (_) {
    return false;
  }
}
