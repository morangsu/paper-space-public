import 'practice_grade.dart';
import 'practice_models.dart';

/// 对一轮模拟考会话统一判分，生成可持久化的考试记录。
///
/// 只处理客观题；题目若在考试期间被删除仍计入总题数并按未作答处理，
/// 保证 [PracticeExamRecord.total] 与本轮 [PracticeExamSession.questionIds]
/// 长度一致，统计口径稳定。
PracticeExamRecord gradePracticeExam({
  required PracticeBank bank,
  required PracticeExamSession session,
  required int submittedAt,
  required bool autoSubmitted,
  required String id,
}) {
  final byId = {for (final question in bank.questions) question.id: question};
  final results = <PracticeExamQuestionResult>[];
  for (final questionId in session.questionIds) {
    final question = byId[questionId];
    final answer = session.answers[questionId];
    final answered = answer != null && !answer.isEmpty && question != null;
    if (!answered) {
      results.add(
        PracticeExamQuestionResult(
          questionId: questionId,
          chapter: question?.chapter ?? '已删除题目',
          correct: false,
          answered: false,
          userAnswer: '',
        ),
      );
      continue;
    }
    final correct = gradePracticeObjective(
      question,
      selectedOptions: answer.selectedOptions.toSet(),
      fillInputs: answer.fillInputs,
    );
    results.add(
      PracticeExamQuestionResult(
        questionId: questionId,
        chapter: question.chapter,
        correct: correct,
        answered: true,
        userAnswer: practiceAnswerDisplay(
          question,
          selectedOptions: answer.selectedOptions.toSet(),
          fillInputs: answer.fillInputs,
        ),
      ),
    );
  }
  return PracticeExamRecord(
    id: id,
    bankId: session.bankId,
    bankTitle: bank.title,
    startedAt: session.startedAt,
    submittedAt: submittedAt,
    durationMs: submittedAt > session.startedAt
        ? submittedAt - session.startedAt
        : 0,
    timeLimitMs: session.timeLimitMs,
    total: session.questionIds.length,
    correct: results.where((result) => result.correct).length,
    unanswered: results.where((result) => !result.answered).length,
    results: List.unmodifiable(results),
    chapter: session.chapter,
    autoSubmitted: autoSubmitted,
  );
}
