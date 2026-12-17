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
    'single' ||
    'single_choice' ||
    'single-choice' ||
    'singlechoice' ||
    'choice' ||
    '单选' ||
    '单选题' => PracticeQuestionType.single,
    'multiple' ||
    'multiple_choice' ||
    'multiple-choice' ||
    'multi' ||
    '多选' ||
    '多选题' ||
    '不定项' => PracticeQuestionType.multiple,
    'judge' ||
    'true_false' ||
    'truefalse' ||
    'tf' ||
    '判断' ||
    '判断题' => PracticeQuestionType.judge,
    'fill' ||
    'fill_blank' ||
    'fillblank' ||
    'blank' ||
    '填空' ||
    '填空题' => PracticeQuestionType.fill,
    'subjective' ||
    'short_answer' ||
    'shortanswer' ||
    'essay' ||
    '主观' ||
    '主观题' ||
    '简答' ||
    '简答题' ||
    '问答' => PracticeQuestionType.subjective,
    _ => null,
  };
}

enum PracticeImportMode { addNew, merge, replace }

/// copyWith 里用于区分「参数没传」与「显式传 null」的哨兵。
const _unset = Object();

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

  PracticeQuestion copyWith({
    String? id,
    String? chapter,
    PracticeQuestionType? type,
    String? stem,
    List<String>? options,
    List<int>? correctOptions,
    Object? judgeAnswer = _unset,
    List<List<String>>? blanks,
    String? referenceAnswer,
    List<String>? scoringPoints,
    double? maxScore,
    String? explanation,
    List<String>? images,
  }) => PracticeQuestion(
    id: id ?? this.id,
    chapter: chapter ?? this.chapter,
    type: type ?? this.type,
    stem: stem ?? this.stem,
    options: options ?? this.options,
    correctOptions: correctOptions ?? this.correctOptions,
    judgeAnswer: identical(judgeAnswer, _unset)
        ? this.judgeAnswer
        : judgeAnswer as bool?,
    blanks: blanks ?? this.blanks,
    referenceAnswer: referenceAnswer ?? this.referenceAnswer,
    scoringPoints: scoringPoints ?? this.scoringPoints,
    maxScore: maxScore ?? this.maxScore,
    explanation: explanation ?? this.explanation,
    images: images ?? this.images,
  );

  String get correctAnswerDisplay {
    switch (type) {
      case PracticeQuestionType.single:
      case PracticeQuestionType.multiple:
        return correctOptions.map(_optionLetter).join('、');
      case PracticeQuestionType.judge:
        return judgeAnswer == true ? '正确' : '错误';
      case PracticeQuestionType.fill:
        return blanks.map((accepted) => accepted.join(' / ')).join('；');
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

  static List<String> _strings(Object? raw) =>
      raw is List ? raw.map((e) => '$e').toList(growable: false) : const [];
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

  PracticeBank copyWith({
    String? title,
    String? source,
    List<PracticeQuestion>? questions,
  }) => PracticeBank(
    id: id,
    title: title ?? this.title,
    source: source ?? this.source,
    createdAt: createdAt,
    questions: questions ?? this.questions,
  );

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
    this.wrongCleared = false,
    this.lastSubjectiveFeedback = '',
    this.lastSubjectiveScore,
    this.lastSubjectiveMax,
    this.lastSubjectiveAt,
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

  /// 用户手动把这道错题标记为已掌握/移出错题本；再次答错会自动恢复。
  final bool wrongCleared;
  final String lastSubjectiveFeedback;
  final double? lastSubjectiveScore;
  final double? lastSubjectiveMax;
  final int? lastSubjectiveAt;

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
    bool? wrongCleared,
    String? lastSubjectiveFeedback,
    double? lastSubjectiveScore,
    double? lastSubjectiveMax,
    int? lastSubjectiveAt,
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
    wrongCleared: wrongCleared ?? this.wrongCleared,
    lastSubjectiveFeedback:
        lastSubjectiveFeedback ?? this.lastSubjectiveFeedback,
    lastSubjectiveScore: lastSubjectiveScore ?? this.lastSubjectiveScore,
    lastSubjectiveMax: lastSubjectiveMax ?? this.lastSubjectiveMax,
    lastSubjectiveAt: lastSubjectiveAt ?? this.lastSubjectiveAt,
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
    'wrongCleared': wrongCleared,
    'lastSubjectiveFeedback': lastSubjectiveFeedback,
    'lastSubjectiveScore': lastSubjectiveScore,
    'lastSubjectiveMax': lastSubjectiveMax,
    'lastSubjectiveAt': lastSubjectiveAt,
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
        subjectiveMaxSum: (json['subjectiveMaxSum'] as num?)?.toDouble() ?? 0,
        wrongCleared: json['wrongCleared'] == true,
        lastSubjectiveFeedback: '${json['lastSubjectiveFeedback'] ?? ''}',
        lastSubjectiveScore: (json['lastSubjectiveScore'] as num?)?.toDouble(),
        lastSubjectiveMax: (json['lastSubjectiveMax'] as num?)?.toDouble(),
        lastSubjectiveAt: (json['lastSubjectiveAt'] as num?)?.toInt(),
      );
}

/// 一轮未完成练习的快照，用于 App 被杀/误返回后的断点续刷。
///
/// `questionIds` 保存本轮题目顺序（包括随机顺序）；`answeredIds` 保存已提交过的题；
/// 计数只用于断点后的本次结果汇总，章节统计始终以全局 `stats` 为准。
class PracticeActiveSession {
  const PracticeActiveSession({
    required this.bankId,
    required this.questionIds,
    required this.index,
    this.chapter,
    this.wrongOnly = false,
    this.questionId,
    this.answeredIds = const [],
    this.objectiveCorrect = 0,
    this.objectiveWrong = 0,
    this.subjectiveAttempts = 0,
    this.subjectiveScoreSum = 0,
    this.subjectiveMaxSum = 0,
    this.optionSeed = 0,
  });

  final String bankId;
  final List<String> questionIds;
  final int index;
  final String? chapter;
  final bool wrongOnly;
  final String? questionId;
  final List<String> answeredIds;
  final int objectiveCorrect;
  final int objectiveWrong;
  final int subjectiveAttempts;
  final double subjectiveScoreSum;
  final double subjectiveMaxSum;

  /// 本轮选项显示顺序的会话种子；0 = 旧数据/无选项随机。
  ///
  /// 与题目顺序分开：题目顺序由 `questionIds` 固定，选项顺序由
  /// `optionSeed + 题目 id` 稳定推导，断点续刷后不会重新打乱。
  final int optionSeed;

  int get answeredCount => answeredIds.length;
  double get subjectiveScoreRate =>
      subjectiveMaxSum > 0 ? subjectiveScoreSum / subjectiveMaxSum : 0;

  Map<String, dynamic> toJson() => {
    'bankId': bankId,
    'questionIds': questionIds,
    'index': index,
    'chapter': chapter,
    'wrongOnly': wrongOnly,
    'questionId': questionId,
    'answeredIds': answeredIds,
    'objectiveCorrect': objectiveCorrect,
    'objectiveWrong': objectiveWrong,
    'subjectiveAttempts': subjectiveAttempts,
    'subjectiveScoreSum': subjectiveScoreSum,
    'subjectiveMaxSum': subjectiveMaxSum,
    if (optionSeed != 0) 'optionSeed': optionSeed,
  };

  static PracticeActiveSession fromJson(Map<String, dynamic> json) =>
      PracticeActiveSession(
        bankId: '${json['bankId'] ?? ''}',
        questionIds: _stringList(json['questionIds']),
        index: (json['index'] as num?)?.toInt() ?? 0,
        chapter: json['chapter'] is String ? json['chapter'] as String : null,
        wrongOnly: json['wrongOnly'] == true,
        questionId: json['questionId'] is String
            ? json['questionId'] as String
            : null,
        answeredIds: _stringList(json['answeredIds']),
        objectiveCorrect: (json['objectiveCorrect'] as num?)?.toInt() ?? 0,
        objectiveWrong: (json['objectiveWrong'] as num?)?.toInt() ?? 0,
        subjectiveAttempts: (json['subjectiveAttempts'] as num?)?.toInt() ?? 0,
        subjectiveScoreSum:
            (json['subjectiveScoreSum'] as num?)?.toDouble() ?? 0,
        subjectiveMaxSum: (json['subjectiveMaxSum'] as num?)?.toDouble() ?? 0,
        optionSeed: (json['optionSeed'] as num?)?.toInt() ?? 0,
      );

  static List<String> _stringList(Object? raw) =>
      raw is List ? raw.map((e) => '$e').toList(growable: false) : const [];
}

class PracticeData {
  const PracticeData({
    this.formatVersion = 1,
    this.banks = const [],
    this.stats = const {},
    this.aiReasoningEffort = '',
    this.activeSession,
  });

  static const empty = PracticeData();

  final int formatVersion;
  final List<PracticeBank> banks;
  final Map<String, PracticeQuestionStats> stats;

  /// 主观题 AI 判分的 reasoning_effort（'' = 不传，交给服务端默认）。
  final String aiReasoningEffort;

  /// 当前未完成的刷题会话；完成/主动结束后清空。
  final PracticeActiveSession? activeSession;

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
    String? aiReasoningEffort,
    PracticeActiveSession? activeSession,
    bool clearActiveSession = false,
  }) => PracticeData(
    formatVersion: formatVersion,
    banks: banks ?? this.banks,
    stats: stats ?? this.stats,
    aiReasoningEffort: aiReasoningEffort ?? this.aiReasoningEffort,
    activeSession: clearActiveSession
        ? null
        : (activeSession ?? this.activeSession),
  );

  Map<String, dynamic> toJson() => {
    'formatVersion': formatVersion,
    'banks': [for (final bank in banks) bank.toJson()],
    'stats': {
      for (final entry in stats.entries) entry.key: entry.value.toJson(),
    },
    'aiReasoningEffort': aiReasoningEffort,
    'activeSession': activeSession?.toJson(),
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
      aiReasoningEffort: '${json['aiReasoningEffort'] ?? ''}',
      activeSession: json['activeSession'] is Map
          ? PracticeActiveSession.fromJson(
              Map<String, dynamic>.from(json['activeSession'] as Map),
            )
          : null,
    );
  }
}

String statsKey(String bankId, String questionId) => '$bankId::$questionId';

/// 便于测试/调试：把模型重新解析为 JSON 字符串。
String encodePracticeData(PracticeData data) => jsonEncode(data.toJson());
