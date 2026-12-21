import 'dart:convert';

/// 刷题模块的领域模型。
///
/// 这个模块与 FSRS 卡库完全隔离：题目、作答统计只存在独立的刷题数据文件里，
/// 不写 notes/cards/review_logs，也不参与同步。
///
/// 外部题库 JSON 的格式见 docs/刷题模块-题库格式.md。
enum PracticeQuestionType { single, multiple, judge, fill, subjective }

/// 主观题 / AI 判分题进入错题本的得分率阈值（低于该值记为错题）。
const double practiceSubjectivePassRate = 0.6;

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

  /// 是否可启用 AI 判分：主观题与填空题。
  bool get supportsAiGrading =>
      this == PracticeQuestionType.subjective ||
      this == PracticeQuestionType.fill;

  /// 新会话中的默认 AI 判分选择：主观题打开，填空题关闭。
  bool get defaultAiGrading => this == PracticeQuestionType.subjective;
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
    '单选题' =>
      PracticeQuestionType.single,
    'multiple' ||
    'multiple_choice' ||
    'multiple-choice' ||
    'multi' ||
    '多选' ||
    '多选题' ||
    '不定项' =>
      PracticeQuestionType.multiple,
    'judge' ||
    'true_false' ||
    'truefalse' ||
    'tf' ||
    '判断' ||
    '判断题' =>
      PracticeQuestionType.judge,
    'fill' ||
    'fill_blank' ||
    'fillblank' ||
    'blank' ||
    '填空' ||
    '填空题' =>
      PracticeQuestionType.fill,
    'subjective' ||
    'short_answer' ||
    'shortanswer' ||
    'essay' ||
    '主观' ||
    '主观题' ||
    '简答' ||
    '简答题' ||
    '问答' =>
      PracticeQuestionType.subjective,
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
  bool get supportsAiGrading => type.supportsAiGrading;
  bool get defaultAiGrading => type.defaultAiGrading;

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
  }) =>
      PracticeQuestion(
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
      judgeAnswer:
          json['judgeAnswer'] is bool ? json['judgeAnswer'] as bool : null,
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
  }) =>
      PracticeBank(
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
    this.lastSubjectiveAnswer = '',
    this.lastSubjectiveSource = '',
    this.subjectiveWrong = false,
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
  final String lastSubjectiveAnswer;

  /// 最近一次评分来源：`ai` / `manual` / 空（旧数据）。
  final String lastSubjectiveSource;

  /// 曾经低分进入错题本；后续高分不会自动清除，需用户手动移出。
  final bool subjectiveWrong;

  double get subjectiveScoreRate =>
      subjectiveMaxSum > 0 ? subjectiveScoreSum / subjectiveMaxSum : 0;

  bool get hasAnyAttempt => attempts > 0 || subjectiveAttempts > 0;

  bool get hasSubjectiveScore =>
      lastSubjectiveScore != null &&
      lastSubjectiveMax != null &&
      lastSubjectiveMax! > 0;

  double get lastSubjectiveScoreRate =>
      hasSubjectiveScore ? lastSubjectiveScore! / lastSubjectiveMax! : 0;

  /// 兼容旧数据：旧版本没有 `subjectiveWrong` 字段，若最近一次得分率低于阈值也视为错题。
  bool get hasSubjectiveWrongRecord =>
      subjectiveWrong ||
      (hasSubjectiveScore &&
          lastSubjectiveScoreRate < practiceSubjectivePassRate);

  bool get subjectiveWrongInBook => hasSubjectiveWrongRecord && !wrongCleared;

  /// 主观/AI 错题最新一次已达标，可建议用户移出错题本（不自动移出）。
  bool get subjectiveRemovalRecommended =>
      subjectiveWrongInBook &&
      hasSubjectiveScore &&
      lastSubjectiveScoreRate >= practiceSubjectivePassRate;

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
    String? lastSubjectiveAnswer,
    String? lastSubjectiveSource,
    bool? subjectiveWrong,
  }) =>
      PracticeQuestionStats(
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
        lastSubjectiveAnswer: lastSubjectiveAnswer ?? this.lastSubjectiveAnswer,
        lastSubjectiveSource: lastSubjectiveSource ?? this.lastSubjectiveSource,
        subjectiveWrong: subjectiveWrong ?? this.subjectiveWrong,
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
        'lastSubjectiveAnswer': lastSubjectiveAnswer,
        'lastSubjectiveSource': lastSubjectiveSource,
        'subjectiveWrong': subjectiveWrong,
      };

  static PracticeQuestionStats fromJson(Map<String, dynamic> json) =>
      PracticeQuestionStats(
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
        correct: (json['correct'] as num?)?.toInt() ?? 0,
        wrong: (json['wrong'] as num?)?.toInt() ?? 0,
        lastWrongAt: (json['lastWrongAt'] as num?)?.toInt(),
        lastAnswer: '${json['lastAnswer'] ?? ''}',
        lastCorrect:
            json['lastCorrect'] is bool ? json['lastCorrect'] as bool : null,
        subjectiveAttempts: (json['subjectiveAttempts'] as num?)?.toInt() ?? 0,
        subjectiveScoreSum:
            (json['subjectiveScoreSum'] as num?)?.toDouble() ?? 0,
        subjectiveMaxSum: (json['subjectiveMaxSum'] as num?)?.toDouble() ?? 0,
        wrongCleared: json['wrongCleared'] == true,
        lastSubjectiveFeedback: '${json['lastSubjectiveFeedback'] ?? ''}',
        lastSubjectiveScore: (json['lastSubjectiveScore'] as num?)?.toDouble(),
        lastSubjectiveMax: (json['lastSubjectiveMax'] as num?)?.toDouble(),
        lastSubjectiveAt: (json['lastSubjectiveAt'] as num?)?.toInt(),
        lastSubjectiveAnswer: '${json['lastSubjectiveAnswer'] ?? ''}',
        lastSubjectiveSource: '${json['lastSubjectiveSource'] ?? ''}',
        subjectiveWrong: json['subjectiveWrong'] == true,
      );
}

/// 单题作答快照：用于答题卡切回已答题目与断点续刷回看。
class PracticeSessionAnswer {
  const PracticeSessionAnswer({
    this.selectedOptions = const [],
    this.fillInputs = const [],
    this.text = '',
    this.submitted = false,
    this.correct,
    this.score,
    this.maxScore,
    this.feedback = '',
    this.gradedByAi = false,
    this.gradeModel,
    this.gradeElapsedMs,
  });

  final List<int> selectedOptions;
  final List<String> fillInputs;
  final String text;
  final bool submitted;
  final bool? correct;
  final double? score;
  final double? maxScore;
  final String feedback;
  final bool gradedByAi;
  final String? gradeModel;
  final int? gradeElapsedMs;

  bool get hasDraft =>
      selectedOptions.isNotEmpty ||
      fillInputs.any((value) => value.trim().isNotEmpty) ||
      text.trim().isNotEmpty;

  bool get isEmpty => !submitted && !hasDraft;

  Map<String, dynamic> toJson() => {
        'selectedOptions': selectedOptions,
        'fillInputs': fillInputs,
        'text': text,
        'submitted': submitted,
        'correct': correct,
        'score': score,
        'maxScore': maxScore,
        'feedback': feedback,
        'gradedByAi': gradedByAi,
        'gradeModel': gradeModel,
        'gradeElapsedMs': gradeElapsedMs,
      };

  static PracticeSessionAnswer fromJson(Map<String, dynamic> json) =>
      PracticeSessionAnswer(
        selectedOptions: (json['selectedOptions'] is List)
            ? (json['selectedOptions'] as List)
                .whereType<num>()
                .map((e) => e.toInt())
                .toList(growable: false)
            : const [],
        fillInputs: (json['fillInputs'] is List)
            ? (json['fillInputs'] as List)
                .map((e) => '$e')
                .toList(growable: false)
            : const [],
        text: '${json['text'] ?? ''}',
        submitted: json['submitted'] == true,
        correct: json['correct'] is bool ? json['correct'] as bool : null,
        score: (json['score'] as num?)?.toDouble(),
        maxScore: (json['maxScore'] as num?)?.toDouble(),
        feedback: '${json['feedback'] ?? ''}',
        gradedByAi: json['gradedByAi'] == true,
        gradeModel:
            json['gradeModel'] is String ? json['gradeModel'] as String : null,
        gradeElapsedMs: (json['gradeElapsedMs'] as num?)?.toInt(),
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
    this.answers = const {},
    this.aiQuestionIds,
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

  /// 单题作答快照；旧断点可能只含 answeredIds，没有这里。
  final Map<String, PracticeSessionAnswer> answers;

  /// 本轮显式选择的 AI 判分题 id；null 表示按题型默认（主观开、填空关）。
  final List<String>? aiQuestionIds;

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
        if (answers.isNotEmpty)
          'answers': {
            for (final entry in answers.entries)
              if (!entry.value.isEmpty) entry.key: entry.value.toJson(),
          },
        if (aiQuestionIds != null) 'aiQuestionIds': aiQuestionIds,
      };

  static PracticeActiveSession fromJson(Map<String, dynamic> json) =>
      PracticeActiveSession(
        bankId: '${json['bankId'] ?? ''}',
        questionIds: _stringList(json['questionIds']),
        index: (json['index'] as num?)?.toInt() ?? 0,
        chapter: json['chapter'] is String ? json['chapter'] as String : null,
        wrongOnly: json['wrongOnly'] == true,
        questionId:
            json['questionId'] is String ? json['questionId'] as String : null,
        answeredIds: _stringList(json['answeredIds']),
        objectiveCorrect: (json['objectiveCorrect'] as num?)?.toInt() ?? 0,
        objectiveWrong: (json['objectiveWrong'] as num?)?.toInt() ?? 0,
        subjectiveAttempts: (json['subjectiveAttempts'] as num?)?.toInt() ?? 0,
        subjectiveScoreSum:
            (json['subjectiveScoreSum'] as num?)?.toDouble() ?? 0,
        subjectiveMaxSum: (json['subjectiveMaxSum'] as num?)?.toDouble() ?? 0,
        optionSeed: (json['optionSeed'] as num?)?.toInt() ?? 0,
        answers: _answers(json['answers']),
        aiQuestionIds: json['aiQuestionIds'] is List
            ? (json['aiQuestionIds'] as List)
                .map((e) => '$e')
                .toList(growable: false)
            : null,
      );

  static Map<String, PracticeSessionAnswer> _answers(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, PracticeSessionAnswer>{};
    for (final entry in raw.entries) {
      if (entry.value is! Map) continue;
      out['${entry.key}'] = PracticeSessionAnswer.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
    return Map.unmodifiable(out);
  }

  static List<String> _stringList(Object? raw) =>
      raw is List ? raw.map((e) => '$e').toList(growable: false) : const [];
}

/// 模拟考中一道题的作答快照（原始选项下标 / 填空输入）。
class PracticeExamAnswer {
  const PracticeExamAnswer({
    this.selectedOptions = const [],
    this.fillInputs = const [],
  });

  final List<int> selectedOptions;
  final List<String> fillInputs;

  bool get isEmpty =>
      selectedOptions.isEmpty && fillInputs.every((e) => e.trim().isEmpty);

  Map<String, dynamic> toJson() => {
        'selectedOptions': selectedOptions,
        'fillInputs': fillInputs,
      };

  static PracticeExamAnswer fromJson(Map<String, dynamic> json) =>
      PracticeExamAnswer(
        selectedOptions: (json['selectedOptions'] is List)
            ? (json['selectedOptions'] as List)
                .whereType<num>()
                .map((e) => e.toInt())
                .toList(growable: false)
            : const [],
        fillInputs: (json['fillInputs'] is List)
            ? (json['fillInputs'] as List)
                .map((e) => '$e')
                .toList(growable: false)
            : const [],
      );
}

/// 未完成的模拟考会话：题目顺序、当前题号、开始/限时和已填答案。
class PracticeExamSession {
  const PracticeExamSession({
    required this.bankId,
    required this.questionIds,
    this.index = 0,
    this.chapter,
    required this.startedAt,
    required this.timeLimitMs,
    this.optionSeed = 0,
    this.answers = const {},
  });

  final String bankId;
  final List<String> questionIds;
  final int index;
  final String? chapter;

  /// 开始时刻（UTC 毫秒时间戳）。
  final int startedAt;

  /// 0 = 不限时；否则为毫秒。
  final int timeLimitMs;
  final int optionSeed;
  final Map<String, PracticeExamAnswer> answers;

  int get answeredCount =>
      answers.values.where((answer) => !answer.isEmpty).length;

  PracticeExamSession copyWith({
    int? index,
    Map<String, PracticeExamAnswer>? answers,
  }) =>
      PracticeExamSession(
        bankId: bankId,
        questionIds: questionIds,
        index: index ?? this.index,
        chapter: chapter,
        startedAt: startedAt,
        timeLimitMs: timeLimitMs,
        optionSeed: optionSeed,
        answers: answers ?? this.answers,
      );

  Map<String, dynamic> toJson() => {
        'bankId': bankId,
        'questionIds': questionIds,
        'index': index,
        'chapter': chapter,
        'startedAt': startedAt,
        'timeLimitMs': timeLimitMs,
        'optionSeed': optionSeed,
        'answers': {
          for (final entry in answers.entries) entry.key: entry.value.toJson(),
        },
      };

  static PracticeExamSession fromJson(Map<String, dynamic> json) {
    final rawAnswers = json['answers'];
    final answers = <String, PracticeExamAnswer>{};
    if (rawAnswers is Map) {
      for (final entry in rawAnswers.entries) {
        if (entry.value is Map) {
          answers['${entry.key}'] = PracticeExamAnswer.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    return PracticeExamSession(
      bankId: '${json['bankId'] ?? ''}',
      questionIds: (json['questionIds'] is List)
          ? (json['questionIds'] as List)
              .map((e) => '$e')
              .toList(growable: false)
          : const [],
      index: (json['index'] as num?)?.toInt() ?? 0,
      chapter: json['chapter'] is String ? json['chapter'] as String : null,
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      timeLimitMs: (json['timeLimitMs'] as num?)?.toInt() ?? 0,
      optionSeed: (json['optionSeed'] as num?)?.toInt() ?? 0,
      answers: answers,
    );
  }
}

/// 模拟考中一道题的判分结果。
class PracticeExamQuestionResult {
  const PracticeExamQuestionResult({
    required this.questionId,
    required this.chapter,
    required this.correct,
    required this.answered,
    required this.userAnswer,
  });

  final String questionId;
  final String chapter;
  final bool correct;
  final bool answered;

  /// 原始选项字母/填空文本；未作答为空串。
  final String userAnswer;

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'chapter': chapter,
        'correct': correct,
        'answered': answered,
        'userAnswer': userAnswer,
      };

  static PracticeExamQuestionResult fromJson(Map<String, dynamic> json) =>
      PracticeExamQuestionResult(
        questionId: '${json['questionId'] ?? ''}',
        chapter: '${json['chapter'] ?? '未分类'}',
        correct: json['correct'] == true,
        answered: json['answered'] != false,
        userAnswer: '${json['userAnswer'] ?? ''}',
      );
}

/// 一次已交卷的模拟考记录（本机保存，不进入刷题同步包）。
class PracticeExamRecord {
  const PracticeExamRecord({
    required this.id,
    required this.bankId,
    required this.bankTitle,
    required this.startedAt,
    required this.submittedAt,
    required this.durationMs,
    required this.timeLimitMs,
    required this.total,
    required this.correct,
    required this.unanswered,
    required this.results,
    this.chapter,
    this.autoSubmitted = false,
  });

  final String id;
  final String bankId;
  final String bankTitle;
  final int startedAt;
  final int submittedAt;
  final int durationMs;
  final int timeLimitMs;
  final int total;
  final int correct;
  final int unanswered;
  final List<PracticeExamQuestionResult> results;
  final String? chapter;
  final bool autoSubmitted;

  int get answered => total - unanswered;
  int get wrong => total - correct - unanswered;
  double get scoreRate => total > 0 ? correct / total : 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'bankId': bankId,
        'bankTitle': bankTitle,
        'startedAt': startedAt,
        'submittedAt': submittedAt,
        'durationMs': durationMs,
        'timeLimitMs': timeLimitMs,
        'total': total,
        'correct': correct,
        'unanswered': unanswered,
        'chapter': chapter,
        'autoSubmitted': autoSubmitted,
        'results': [for (final result in results) result.toJson()],
      };

  static PracticeExamRecord fromJson(Map<String, dynamic> json) {
    final results = <PracticeExamQuestionResult>[];
    if (json['results'] is List) {
      for (final item in json['results'] as List) {
        if (item is Map) {
          results.add(
            PracticeExamQuestionResult.fromJson(
              Map<String, dynamic>.from(item),
            ),
          );
        }
      }
    }
    final total = (json['total'] as num?)?.toInt() ?? results.length;
    final correct = (json['correct'] as num?)?.toInt() ?? 0;
    final unanswered = (json['unanswered'] as num?)?.toInt() ??
        results.where((result) => !result.answered).length;
    if (total < 0 ||
        correct < 0 ||
        unanswered < 0 ||
        correct + unanswered > total) {
      throw const FormatException('模拟考记录统计不一致');
    }
    return PracticeExamRecord(
      id: '${json['id'] ?? ''}',
      bankId: '${json['bankId'] ?? ''}',
      bankTitle: '${json['bankTitle'] ?? ''}',
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      submittedAt: (json['submittedAt'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      timeLimitMs: (json['timeLimitMs'] as num?)?.toInt() ?? 0,
      total: total,
      correct: correct,
      unanswered: unanswered,
      results: List.unmodifiable(results),
      chapter: json['chapter'] is String ? json['chapter'] as String : null,
      autoSubmitted: json['autoSubmitted'] == true,
    );
  }
}

class PracticeData {
  const PracticeData({
    this.formatVersion = 1,
    this.banks = const [],
    this.stats = const {},
    this.aiReasoningEffort = '',
    this.activeSession,
    this.activeExam,
    this.examHistory = const [],
  });

  static const empty = PracticeData();

  final int formatVersion;
  final List<PracticeBank> banks;
  final Map<String, PracticeQuestionStats> stats;

  /// 主观题 AI 判分的 reasoning_effort（'' = 不传，交给服务端默认）。
  final String aiReasoningEffort;

  /// 当前未完成的刷题会话；完成/主动结束后清空。
  final PracticeActiveSession? activeSession;

  /// 未完成的模拟考会话；与普通刷题断点分开，交卷/放弃后清空。
  final PracticeExamSession? activeExam;

  /// 最近完成的模拟考记录（本机保存，最多保留 [maxExamHistory] 条）。
  final List<PracticeExamRecord> examHistory;

  static const int maxExamHistory = 50;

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
    PracticeExamSession? activeExam,
    bool clearActiveExam = false,
    List<PracticeExamRecord>? examHistory,
  }) =>
      PracticeData(
        formatVersion: formatVersion,
        banks: banks ?? this.banks,
        stats: stats ?? this.stats,
        aiReasoningEffort: aiReasoningEffort ?? this.aiReasoningEffort,
        activeSession:
            clearActiveSession ? null : (activeSession ?? this.activeSession),
        activeExam: clearActiveExam ? null : (activeExam ?? this.activeExam),
        examHistory: examHistory ?? this.examHistory,
      );

  Map<String, dynamic> toJson() => {
        'formatVersion': formatVersion,
        'banks': [for (final bank in banks) bank.toJson()],
        'stats': {
          for (final entry in stats.entries) entry.key: entry.value.toJson(),
        },
        'aiReasoningEffort': aiReasoningEffort,
        'activeSession': activeSession?.toJson(),
        'activeExam': activeExam?.toJson(),
        'examHistory': [for (final record in examHistory) record.toJson()],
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
      activeExam: json['activeExam'] is Map
          ? PracticeExamSession.fromJson(
              Map<String, dynamic>.from(json['activeExam'] as Map),
            )
          : null,
      examHistory: _parseExamHistory(json['examHistory']),
    );
  }

  static List<PracticeExamRecord> _parseExamHistory(Object? raw) {
    if (raw is! List) return const [];
    final out = <PracticeExamRecord>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        out.add(PracticeExamRecord.fromJson(Map<String, dynamic>.from(item)));
      } on Object {
        // 单条历史损坏时跳过，不阻断整个题库加载。
      }
      if (out.length >= maxExamHistory) break;
    }
    return List.unmodifiable(out);
  }
}

String statsKey(String bankId, String questionId) => '$bankId::$questionId';

/// 便于测试/调试：把模型重新解析为 JSON 字符串。
String encodePracticeData(PracticeData data) => jsonEncode(data.toJson());
