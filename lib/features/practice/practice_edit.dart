import 'practice_import.dart';
import 'practice_models.dart';

/// 导入预览/题目编辑的纯函数：校验、批量修正与清洗。

/// 返回题目当前的校验问题；null 表示可以导入。
String? validatePracticeQuestion(PracticeQuestion q) {
  if (q.id.trim().isEmpty) return '题号为空';
  if (q.chapter.trim().isEmpty) return '章节为空';
  if (q.stem.trim().isEmpty) return '题干为空';
  switch (q.type) {
    case PracticeQuestionType.single:
    case PracticeQuestionType.multiple:
      if (q.options.length < 2) return '选择题至少需要 2 个选项';
      if (q.options.any((option) => option.trim().isEmpty)) return '选项内容为空';
      if (q.correctOptions.isEmpty) return '缺少正确答案';
      if (q.correctOptions.any((i) => i < 0 || i >= q.options.length)) {
        return '正确答案超出选项范围';
      }
      if (q.type == PracticeQuestionType.single &&
          q.correctOptions.length != 1) {
        return '单选题只能有一个正确答案';
      }
      if (q.correctOptions.toSet().length != q.correctOptions.length) {
        return '正确答案有重复选项';
      }
      break;
    case PracticeQuestionType.judge:
      if (q.judgeAnswer == null) return '缺少判断答案';
      break;
    case PracticeQuestionType.fill:
      if (q.blanks.isEmpty) return '缺少填空答案';
      if (q.blanks.any(
        (accepted) => accepted.isEmpty ||
            accepted.any((answer) => answer.trim().isEmpty),
      )) {
        return '存在空的填空答案';
      }
      break;
    case PracticeQuestionType.subjective:
      if (q.referenceAnswer.trim().isEmpty && q.scoringPoints.isEmpty) {
        return '主观题需要参考答案或评分要点';
      }
      if (q.maxScore <= 0) return '满分必须大于 0';
      break;
  }
  return null;
}

/// 清洗一道题的文本字段（不改动答案语义）。
PracticeQuestion trimPracticeQuestion(PracticeQuestion q) {
  String clean(String value) => value.trim();
  final chapter = clean(q.chapter);
  final scoring = [
    for (final point in q.scoringPoints)
      if (clean(point).isNotEmpty) clean(point),
  ];
  return q.copyWith(
    id: clean(q.id),
    chapter: chapter.isEmpty ? '未分类' : chapter,
    stem: clean(q.stem),
    options: [for (final option in q.options) clean(option)],
    blanks: [
      for (final accepted in q.blanks) [for (final a in accepted) clean(a)],
    ],
    referenceAnswer: clean(q.referenceAnswer),
    scoringPoints: scoring,
    explanation: clean(q.explanation),
  );
}

PracticeImportResult trimPracticeImport(PracticeImportResult result) =>
    result.copyWith(
      title: result.title.trim(),
      source: result.source.trim(),
      questions: [for (final q in result.questions) trimPracticeQuestion(q)],
    );

PracticeImportResult setPracticeImportChapter(
  PracticeImportResult result,
  String chapter,
) {
  final cleaned = chapter.trim().isEmpty ? '未分类' : chapter.trim();
  return result.copyWith(
    questions: [for (final q in result.questions) q.copyWith(chapter: cleaned)],
  );
}

/// 按标准化题干去重，保留首次出现的题目。
PracticeImportResult dedupePracticeImportByStem(PracticeImportResult result) {
  final seen = <String>{};
  final out = <PracticeQuestion>[];
  for (final q in result.questions) {
    final key = q.stem.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (seen.add(key)) out.add(q);
  }
  return result.copyWith(questions: out);
}

/// 替换指定下标的题目；越界时原样返回。
PracticeImportResult replacePracticeImportQuestion(
  PracticeImportResult result,
  int index,
  PracticeQuestion question,
) {
  if (index < 0 || index >= result.questions.length) return result;
  final questions = [...result.questions];
  questions[index] = question;
  return result.copyWith(questions: questions);
}

/// 移除指定下标的题目；越界时原样返回。
PracticeImportResult removePracticeImportQuestion(
  PracticeImportResult result,
  int index,
) {
  if (index < 0 || index >= result.questions.length) return result;
  final questions = [...result.questions]..removeAt(index);
  return result.copyWith(questions: questions);
}
