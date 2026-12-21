import 'practice_models.dart';

/// 已作答：客观题标准判分次数，或主观题/AI 判分次数任一大于 0。
bool isPracticeQuestionAnswered(
  PracticeQuestion question,
  PracticeQuestionStats stats,
) =>
    stats.attempts > 0 ||
    (question.supportsAiGrading && stats.subjectiveAttempts > 0);

/// 客观题错题（标准答案判错，仍未手动移出）。
bool isObjectiveWrongQuestion(
  PracticeQuestion question,
  PracticeQuestionStats stats,
) =>
    question.isObjective && stats.wrong > 0 && !stats.wrongCleared;

/// 主观题 / 使用 AI 判分的填空题：低分进入错题本，未手动移出。
bool isLowScoreWrongQuestion(
  PracticeQuestion question,
  PracticeQuestionStats stats,
) =>
    question.supportsAiGrading && stats.subjectiveWrongInBook;

bool isPracticeWrongQuestion(
  PracticeQuestion question,
  PracticeQuestionStats stats,
) =>
    isObjectiveWrongQuestion(question, stats) ||
    isLowScoreWrongQuestion(question, stats);

class PracticeChapterSummary {
  const PracticeChapterSummary({
    required this.chapter,
    required this.questionCount,
    required this.objectiveCount,
    required this.subjectiveCount,
    required this.answeredQuestions,
    required this.wrongQuestions,
    required this.attempts,
    required this.wrongAttempts,
    required this.subjectiveAttempts,
    required this.subjectiveScoreSum,
    required this.subjectiveMaxSum,
    this.subjectiveWrongQuestions = 0,
  });

  final String chapter;
  final int questionCount;
  final int objectiveCount;
  final int subjectiveCount;
  final int answeredQuestions;
  final int wrongQuestions;
  final int attempts;
  final int wrongAttempts;
  final int subjectiveAttempts;
  final double subjectiveScoreSum;
  final double subjectiveMaxSum;
  final int subjectiveWrongQuestions;

  int get totalWrongQuestions => wrongQuestions + subjectiveWrongQuestions;

  int get unansweredObjective => objectiveCount - answeredQuestions;
  double get accuracy =>
      attempts > 0 ? (attempts - wrongAttempts) / attempts : 0;
  double get errorRate => attempts > 0 ? wrongAttempts / attempts : 0;
  double get wrongQuestionRatio =>
      objectiveCount > 0 ? wrongQuestions / objectiveCount : 0;
  double get subjectiveScoreRate =>
      subjectiveMaxSum > 0 ? subjectiveScoreSum / subjectiveMaxSum : 0;
}

class PracticeOverallSummary {
  const PracticeOverallSummary({
    required this.questionCount,
    required this.objectiveCount,
    required this.subjectiveCount,
    required this.answeredQuestions,
    required this.wrongQuestions,
    required this.attempts,
    required this.wrongAttempts,
    required this.subjectiveAttempts,
    required this.subjectiveScoreSum,
    required this.subjectiveMaxSum,
    this.subjectiveWrongQuestions = 0,
  });

  final int questionCount;
  final int objectiveCount;
  final int subjectiveCount;
  final int answeredQuestions;
  final int wrongQuestions;
  final int attempts;
  final int wrongAttempts;
  final int subjectiveAttempts;
  final double subjectiveScoreSum;
  final double subjectiveMaxSum;
  final int subjectiveWrongQuestions;

  int get totalWrongQuestions => wrongQuestions + subjectiveWrongQuestions;

  int get correctAttempts => attempts - wrongAttempts;
  double get accuracy => attempts > 0 ? correctAttempts / attempts : 0;
  double get errorRate => attempts > 0 ? wrongAttempts / attempts : 0;
  double get subjectiveScoreRate =>
      subjectiveMaxSum > 0 ? subjectiveScoreSum / subjectiveMaxSum : 0;
  double get progress =>
      objectiveCount > 0 ? answeredQuestions / objectiveCount : 0;
}

List<PracticeChapterSummary> buildChapterSummaries(
  PracticeBank bank,
  PracticeData data,
) {
  final chapters = bank.chapterList;
  final result = <PracticeChapterSummary>[];
  for (final chapter in chapters) {
    var questionCount = 0;
    var objectiveCount = 0;
    var subjectiveCount = 0;
    var answeredQuestions = 0;
    var wrongQuestions = 0;
    var attempts = 0;
    var wrongAttempts = 0;
    var subjectiveAttempts = 0;
    var subjectiveScoreSum = 0.0;
    var subjectiveMaxSum = 0.0;
    var subjectiveWrongQuestions = 0;
    for (final question in bank.questions) {
      if (question.chapter != chapter) continue;
      questionCount++;
      final stats = data.statsFor(bank.id, question.id);
      if (question.isObjective) {
        objectiveCount++;
        if (isPracticeQuestionAnswered(question, stats)) answeredQuestions++;
        if (isObjectiveWrongQuestion(question, stats)) wrongQuestions++;
        attempts += stats.attempts;
        wrongAttempts += stats.wrong;
      } else {
        subjectiveCount++;
        subjectiveAttempts += stats.subjectiveAttempts;
        subjectiveScoreSum += stats.subjectiveScoreSum;
        subjectiveMaxSum += stats.subjectiveMaxSum;
      }
      if (isLowScoreWrongQuestion(question, stats)) {
        subjectiveWrongQuestions++;
      }
    }
    result.add(
      PracticeChapterSummary(
        chapter: chapter,
        questionCount: questionCount,
        objectiveCount: objectiveCount,
        subjectiveCount: subjectiveCount,
        answeredQuestions: answeredQuestions,
        wrongQuestions: wrongQuestions,
        attempts: attempts,
        wrongAttempts: wrongAttempts,
        subjectiveAttempts: subjectiveAttempts,
        subjectiveScoreSum: subjectiveScoreSum,
        subjectiveMaxSum: subjectiveMaxSum,
        subjectiveWrongQuestions: subjectiveWrongQuestions,
      ),
    );
  }
  return result;
}

PracticeOverallSummary buildOverallSummary(
  PracticeBank bank,
  PracticeData data,
) {
  final chapters = buildChapterSummaries(bank, data);
  var answeredQuestions = 0;
  var wrongQuestions = 0;
  var attempts = 0;
  var wrongAttempts = 0;
  var subjectiveAttempts = 0;
  var subjectiveScoreSum = 0.0;
  var subjectiveMaxSum = 0.0;
  var subjectiveWrongQuestions = 0;
  for (final chapter in chapters) {
    answeredQuestions += chapter.answeredQuestions;
    wrongQuestions += chapter.wrongQuestions;
    attempts += chapter.attempts;
    wrongAttempts += chapter.wrongAttempts;
    subjectiveAttempts += chapter.subjectiveAttempts;
    subjectiveScoreSum += chapter.subjectiveScoreSum;
    subjectiveMaxSum += chapter.subjectiveMaxSum;
    subjectiveWrongQuestions += chapter.subjectiveWrongQuestions;
  }
  return PracticeOverallSummary(
    questionCount: bank.questions.length,
    objectiveCount: bank.objectiveCount,
    subjectiveCount: bank.subjectiveCount,
    answeredQuestions: answeredQuestions,
    wrongQuestions: wrongQuestions,
    attempts: attempts,
    wrongAttempts: wrongAttempts,
    subjectiveAttempts: subjectiveAttempts,
    subjectiveScoreSum: subjectiveScoreSum,
    subjectiveMaxSum: subjectiveMaxSum,
    subjectiveWrongQuestions: subjectiveWrongQuestions,
  );
}

String buildChapterStatsCsv(PracticeBank bank, PracticeData data) {
  final rows = <List<String>>[
    const [
      '章节',
      '题目数',
      '客观题数',
      '已作答客观题',
      '未作答客观题',
      '错题数',
      '错误次数',
      '错误率',
      '正确率',
      '主观题数',
      '主观题作答次数',
      '主观题平均得分率',
      '主观/AI错题数',
    ],
  ];
  for (final c in buildChapterSummaries(bank, data)) {
    rows.add([
      c.chapter,
      '${c.questionCount}',
      '${c.objectiveCount}',
      '${c.answeredQuestions}',
      '${c.unansweredObjective}',
      '${c.wrongQuestions}',
      '${c.wrongAttempts}',
      _percent(c.errorRate),
      _percent(c.accuracy),
      '${c.subjectiveCount}',
      '${c.subjectiveAttempts}',
      _percent(c.subjectiveScoreRate),
      '${c.subjectiveWrongQuestions}',
    ]);
  }
  return _rowsToCsv(rows);
}

String buildWrongQuestionsCsv(PracticeBank bank, PracticeData data) {
  final rows = <List<String>>[
    const [
      '章节',
      '题号',
      '题型',
      '题干',
      '错误次数',
      '最近错误时间',
      '我的答案',
      '正确答案',
      '解析',
      '主观/AI得分',
      '评分来源',
      '建议移出',
    ],
  ];
  for (final q in bank.questions) {
    final stats = data.statsFor(bank.id, q.id);
    if (!isPracticeWrongQuestion(q, stats)) continue;
    final subjective = isLowScoreWrongQuestion(q, stats);
    final lastAt = subjective ? stats.lastSubjectiveAt : stats.lastWrongAt;
    final myAnswer = subjective
        ? (stats.lastSubjectiveAnswer.isNotEmpty
            ? stats.lastSubjectiveAnswer
            : stats.lastAnswer)
        : stats.lastAnswer;
    final scoreText = stats.hasSubjectiveScore
        ? '${stats.lastSubjectiveScore!.toStringAsFixed(1)}/${stats.lastSubjectiveMax!.toStringAsFixed(1)}'
        : '';
    rows.add([
      q.chapter,
      q.id,
      q.typeLabel,
      q.stem,
      subjective ? '${stats.subjectiveAttempts}' : '${stats.wrong}',
      _formatTime(lastAt),
      myAnswer,
      q.correctAnswerDisplay,
      q.explanation,
      scoreText,
      stats.lastSubjectiveSource,
      stats.subjectiveRemovalRecommended ? '是' : '',
    ]);
  }
  return _rowsToCsv(rows);
}

/// 导出本机全部模拟考记录（最近在前）的 CSV；不含题目正文，避免导出文件过大。
String buildExamHistoryCsv(PracticeData data, {String? bankId}) {
  final rows = <List<String>>[
    const [
      '交卷时间',
      '题库',
      '章节',
      '得分率',
      '答对',
      '总题数',
      '未作答',
      '用时秒',
      '限时秒',
      '自动交卷',
      '错题ID',
    ],
  ];
  for (final record in data.examHistory) {
    if (bankId != null && record.bankId != bankId) continue;
    final wrongIds = record.results
        .where((result) => !result.correct)
        .map((result) => result.questionId)
        .join(' ');
    rows.add([
      _formatTime(record.submittedAt),
      record.bankTitle,
      record.chapter ?? '全部章节',
      _percent(record.scoreRate),
      '${record.correct}',
      '${record.total}',
      '${record.unanswered}',
      '${(record.durationMs / 1000).round()}',
      record.timeLimitMs > 0 ? '${(record.timeLimitMs / 1000).round()}' : '不限时',
      record.autoSubmitted ? '是' : '否',
      wrongIds,
    ]);
  }
  return _rowsToCsv(rows);
}

String _percent(double value) => '${(value * 100).toStringAsFixed(1)}%';

String _formatTime(int? milliseconds) {
  if (milliseconds == null || milliseconds <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

String _rowsToCsv(List<List<String>> rows) {
  return rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
}

String _csvCell(String value) {
  // 防 CSV 公式注入：Excel/WPS/Sheets 会把以 = + - @ 开头的单元格当公式。
  // 题库内容可能来自外部导入，导出后即使被表格软件打开也不应执行公式。
  final firstNonSpace = value.replaceFirst(RegExp(r'^\s+'), '');
  if (firstNonSpace.isNotEmpty && '=+-@'.contains(firstNonSpace[0])) {
    value = "'$value";
  }
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
