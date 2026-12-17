import 'dart:convert';

/// 刷题模块的领域模型。
///
/// 这个模块与 FSRS 卡库完全隔离：题目、作答统计只存在独立的刷题数据文件里，
/// 不写 notes/cards/review_logs，也不参与同步。
///
/// 外部题库 JSON 的格式见 docs/刷题模块-题库格式.md。
enum PracticeQuestionType { single, multiple, judge, fill, subjective }

extension PracticeQuestionTypeX on PracticeQuestionType {
  String get wire => name;

  String get label => switch (this) {
    PracticeQuestionType.single => '单选',
    PracticeQuestionType.multiple => '多选',
    PracticeQuestionType.judge => '判断',
    PracticeQuestionType.fill => '填空',
    PracticeQuestionType.subjective => '主观题',
  };

  bool get isObjective => this != PracticeQuestionType.subjective;

  bool get isChoice =>
      this == PracticeQuestionType.single ||
      this == PracticeQuestionType.multiple ||
      this == PracticeQuestionType.judge;
}

/// 把外部 JSON 的题型别名归一化。
PracticeQuestionType? parsePracticeQuestionType(Object? raw) {
  final value = '${raw ?? ''}'.trim().toLowerCase();
  return switch (value) {
    'single' || 'single_choice' || 'single-choice' || 'singlechoice' || 'choice' || '单选' || '单选题' =>
      PracticeQuestionType.single,
    'multiple' || 'multiple_choice' || 'multiple-choice' || 'multi' || '多选' || '多选题' || '不定项' =>
      PracticeQuestionType.multiple,
    'judge' || 'true_false' || 'truefalse' || 'tf' || '判断' || '判断题' =>
      PracticeQuestionType.judge,
    'fill' || 'fill_blank' || 'fillblank' || 'blank' || '填空' || '填空题' =>
      PracticeQuestionType.fill,
    'subjective' || 'short_answer' || 'shortanswer' || 'essay' || '主观' || '主观题' || '简答' || '简答题' || '问答' =>
      PracticeQuestionType.subjective,
    _ => null,
  };
}

class PracticeQuestion {
  const PracticeQuestion({
    required this.id,
    required this.chapter,
    required this.type,
    required this.stem,
    this.options = const [],
    this.correctOptions = const [],
    this.judgeAnswer,
    this.blanks = const [],
    this.referenceAnswer = '',
    this.scoringPoints = const [],
    this.maxScore = 10,
    this.explanation = '',
    this.images = const [],
  });

  final String id;
  final String chapter;
  final PracticeQuestionType type;
  final String stem;

  /// 单选/多选/判断的选项文本（不含 A. 前缀），顺序即 A/B/C...。
  final List<String> options;

  /// 单选/多选的正确选项下标（0 起）。
  final List<int> correctOptions;

  /// 判断题答案：true = 正确，false = 错误。
  final bool? judgeAnswer;

  /// 填空题：每个空的可接受答案列表（大小写/空白归一化后比较）。
  final List<List<String>> blanks;

  /// 主观题参考答案与评分要点。
  final String referenceAnswer;
  final List<String> scoringPoints;
  final double maxScore;

  final String explanation;

  /// 可选图片（data URL 或纯 base64）。数量很少，直接随 JSON 保存。
  final List<String> images;

  bool get isObjective => type.isObjective;
  String get typeLabel => type.label;

  PracticeQuestion copyWith({String? id}) => PracticeQuestion(
    id: id ?? this.id,
    chapter: chapter,
    type: type,
    stem: stem,
    options: options,
    correctOptions: correctOptions,
    judgeAnswer: judgeAnswer,
    blanks: blanks,
    referenceAnswer: referenceAnswer,
    scoringPoints: scoringPoints,
    maxScore: maxScore,
    explanation: explanation,
    images: images,
  );

  String get correctAnswerDisplay {
    switch (type) {
      case PracticeQuestionType.single:
      case PracticeQuestionType.multiple:
        return correctOptions.map(_optionLetter).join('、');
      case PracticeQuestionType.judge:
        return judgeAnswer == true ? '正确' : '错误';
      case PracticeQuestionType.fill:
        return blanks
            .map((accepted) => accepted.join(' / '))
            .join('；');
      case PracticeQuestionType.subjective:
        return referenceAnswer.isEmpty ? '（未提供参考答案）' : referenceAnswer;
    }
  }

  static String _optionLetter(int index) =>
      String.fromCharCode('A'.codeUnitAt(0) + index);

  Map<String, dynamic> toJson() => {
    'id': id,
    'chapter': chapter,
    'type': type.wire,
    'stem': stem,
    'options': options,
    'correctOptions': correctOptions,
    'judgeAnswer': judgeAnswer,
    'blanks': blanks,
    'referenceAnswer': referenceAnswer,
    'scoringPoints': scoringPoints,
    'maxScore': maxScore,
    'explanation': explanation,
    'images': images,
  };

  static PracticeQuestion fromJson(Map<String, dynamic> json) {
    final type = parsePracticeQuestionType(json['type']);
    if (type == null) {
      throw const FormatException('题目缺少合法 type');
    }
    return PracticeQuestion(
      id: '${json['id'] ?? ''}',
      chapter: '${json['chapter'] ?? '未分类'}',
      type: type,
      stem: '${json['stem'] ?? ''}',
      options: _strings(json['options']),
      correctOptions: _ints(json['correctOptions']),
      judgeAnswer: json['judgeAnswer'] is bool
          ? json['judgeAnswer'] as bool
          : null,
      blanks: _nestedStrings(json['blanks']),
      referenceAnswer: '${json['referenceAnswer'] ?? ''}',
      scoringPoints: _strings(json['scoringPoints']),
      maxScore: _double(json['maxScore'], 10),
      explanation: '${json['explanation'] ?? ''}',
      images: _strings(json['images']),
    );
  }

  static List<String> _strings(Object? raw) => raw is List
      ? raw.map((e) => '$e').toList(growable: false)
      : const [];
  static List<int> _ints(Object? raw) => raw is List
      ? raw.whereType<num>().map((e) => e.toInt()).toList(growable: false)
      : const [];
  static List<List<String>> _nestedStrings(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is List)
          item.map((e) => '$e').toList(growable: false)
        else
          <String>['$item'],
    ];
  }

  static double _double(Object? raw, double fallback) {
    if (raw is num) return raw.toDouble();
    return double.tryParse('${raw ?? ''}') ?? fallback;
  }
}

class PracticeBank {
  const PracticeBank({
    required this.id,
    required this.title,
    required this.source,
    required this.createdAt,
    required this.questions,
  });

  final String id;
  final String title;
  final String source;
  final int createdAt;
  final List<PracticeQuestion> questions;

  int get objectiveCount => questions.where((q) => q.isObjective).length;
  int get subjectiveCount => questions.length - objectiveCount;

  /// 按题目首次出现的顺序返回章节列表。
  List<String> get chapterList {
    final seen = <String>{};
    final out = <String>[];
    for (final q in questions) {
      if (seen.add(q.chapter)) out.add(q.chapter);
    }
    return out;
  }

  PracticeQuestion? questionById(String id) {
    for (final q in questions) {
      if (q.id == id) return q;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'source': source,
    'createdAt': createdAt,
    'questions': [for (final q in questions) q.toJson()],
  };

  static PracticeBank fromJson(Map<String, dynamic> json) => PracticeBank(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? '未命名题库'}',
    source: '${json['source'] ?? ''}',
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    questions: [
      for (final item in (json['questions'] as List? ?? const []))
        PracticeQuestion.fromJson(Map<String, dynamic>.from(item as Map)),
    ],
  );
}

class PracticeQuestionStats {
  const PracticeQuestionStats({
    this.attempts = 0,
    this.correct = 0,
    this.wrong = 0,
    this.lastWrongAt,
    this.lastAnswer = '',
    this.lastCorrect,
    this.subjectiveAttempts = 0,
    this.subjectiveScoreSum = 0,
    this.subjectiveMaxSum = 0,
  });

  final int attempts;
  final int correct;
  final int wrong;
  final int? lastWrongAt;
  final String lastAnswer;
  final bool? lastCorrect;
  final int subjectiveAttempts;
  final double subjectiveScoreSum;
  final double subjectiveMaxSum;

  double get subjectiveScoreRate =>
      subjectiveMaxSum > 0 ? subjectiveScoreSum / subjectiveMaxSum : 0;

  PracticeQuestionStats copyWith({
    int? attempts,
    int? correct,
    int? wrong,
    int? lastWrongAt,
    String? lastAnswer,
    bool? lastCorrect,
    int? subjectiveAttempts,
    double? subjectiveScoreSum,
    double? subjectiveMaxSum,
  }) => PracticeQuestionStats(
    attempts: attempts ?? this.attempts,
    correct: correct ?? this.correct,
    wrong: wrong ?? this.wrong,
    lastWrongAt: lastWrongAt ?? this.lastWrongAt,
    lastAnswer: lastAnswer ?? this.lastAnswer,
    lastCorrect: lastCorrect ?? this.lastCorrect,
    subjectiveAttempts: subjectiveAttempts ?? this.subjectiveAttempts,
    subjectiveScoreSum: subjectiveScoreSum ?? this.subjectiveScoreSum,
    subjectiveMaxSum: subjectiveMaxSum ?? this.subjectiveMaxSum,
  );

  Map<String, dynamic> toJson() => {
    'attempts': attempts,
    'correct': correct,
    'wrong': wrong,
    'lastWrongAt': lastWrongAt,
    'lastAnswer': lastAnswer,
    'lastCorrect': lastCorrect,
    'subjectiveAttempts': subjectiveAttempts,
    'subjectiveScoreSum': subjectiveScoreSum,
    'subjectiveMaxSum': subjectiveMaxSum,
  };

  static PracticeQuestionStats fromJson(Map<String, dynamic> json) =>
      PracticeQuestionStats(
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
        correct: (json['correct'] as num?)?.toInt() ?? 0,
        wrong: (json['wrong'] as num?)?.toInt() ?? 0,
        lastWrongAt: (json['lastWrongAt'] as num?)?.toInt(),
        lastAnswer: '${json['lastAnswer'] ?? ''}',
        lastCorrect: json['lastCorrect'] is bool
            ? json['lastCorrect'] as bool
            : null,
        subjectiveAttempts: (json['subjectiveAttempts'] as num?)?.toInt() ?? 0,
        subjectiveScoreSum:
            (json['subjectiveScoreSum'] as num?)?.toDouble() ?? 0,
        subjectiveMaxSum:
            (json['subjectiveMaxSum'] as num?)?.toDouble() ?? 0,
      );
}

class PracticeData {
  const PracticeData({
    this.formatVersion = 1,
    this.banks = const [],
    this.stats = const {},
  });

  static const empty = PracticeData();

  final int formatVersion;
  final List<PracticeBank> banks;
  final Map<String, PracticeQuestionStats> stats;

  PracticeBank? bankById(String id) {
    for (final bank in banks) {
      if (bank.id == id) return bank;
    }
    return null;
  }

  PracticeQuestionStats statsFor(String bankId, String questionId) =>
      stats[statsKey(bankId, questionId)] ?? const PracticeQuestionStats();

  PracticeData copyWith({
    List<PracticeBank>? banks,
    Map<String, PracticeQuestionStats>? stats,
  }) => PracticeData(
    formatVersion: formatVersion,
    banks: banks ?? this.banks,
    stats: stats ?? this.stats,
  );

  Map<String, dynamic> toJson() => {
    'formatVersion': formatVersion,
    'banks': [for (final bank in banks) bank.toJson()],
    'stats': {
      for (final entry in stats.entries) entry.key: entry.value.toJson(),
    },
  };

  static PracticeData fromJson(Map<String, dynamic> json) {
    final rawStats = json['stats'];
    return PracticeData(
      formatVersion: (json['formatVersion'] as num?)?.toInt() ?? 1,
      banks: [
        for (final item in (json['banks'] as List? ?? const []))
          PracticeBank.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      stats: {
        if (rawStats is Map)
          for (final entry in rawStats.entries)
            '${entry.key}': PracticeQuestionStats.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            ),
      },
    );
  }
}

String statsKey(String bankId, String questionId) => '$bankId::$questionId';

/// 便于测试/调试：把模型重新解析为 JSON 字符串。
String encodePracticeData(PracticeData data) => jsonEncode(data.toJson());
