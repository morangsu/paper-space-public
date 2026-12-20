import 'practice_models.dart';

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
    for (final question in bank.questions) {
      if (question.chapter != chapter) continue;
      questionCount++;
      final stats = data.statsFor(bank.id, question.id);
      if (question.isObjective) {
        objectiveCount++;
        if (stats.attempts > 0) answeredQuestions++;
        if (stats.wrong > 0 && !stats.wrongCleared) wrongQuestions++;
        attempts += stats.attempts;
        wrongAttempts += stats.wrong;
      } else {
        subjectiveCount++;
        subjectiveAttempts += stats.subjectiveAttempts;
        subjectiveScoreSum += stats.subjectiveScoreSum;
        subjectiveMaxSum += stats.subjectiveMaxSum;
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
  for (final chapter in chapters) {
    answeredQuestions += chapter.answeredQuestions;
    wrongQuestions += chapter.wrongQuestions;
    attempts += chapter.attempts;
    wrongAttempts += chapter.wrongAttempts;
    subjectiveAttempts += chapter.subjectiveAttempts;
    subjectiveScoreSum += chapter.subjectiveScoreSum;
    subjectiveMaxSum += chapter.subjectiveMaxSum;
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
    ]);
  }
  return _rowsToCsv(rows);
}

String buildWrongQuestionsCsv(PracticeBank bank, PracticeData data) {
  final rows = <List<String>>[
    const ['章节', '题号', '题型', '题干', '错误次数', '最近错误时间', '我的答案', '正确答案', '解析'],
  ];
  for (final q in bank.questions) {
    if (!q.isObjective) continue;
    final stats = data.statsFor(bank.id, q.id);
    if (stats.wrong <= 0 || stats.wrongCleared) continue;
    rows.add([
      q.chapter,
      q.id,
      q.typeLabel,
      q.stem,
      '${stats.wrong}',
      _formatTime(stats.lastWrongAt),
      stats.lastAnswer,
      q.correctAnswerDisplay,
      q.explanation,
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
  if (firstNonSpace.isNotEmpty &&
      '=+-@'.contains(firstNonSpace[0])) {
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
