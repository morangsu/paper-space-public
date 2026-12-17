import 'practice_models.dart';

String normalizePracticeFill(String input) => input
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll(RegExp(r'[，,。.；;：:！!？?、]'), '');

String practiceOptionLetter(int index) =>
    String.fromCharCode('A'.codeUnitAt(0) + index);

bool _sameIndices(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// 客观题判分。主观题不在这里判，返回 false。
bool gradePracticeObjective(
  PracticeQuestion question, {
  required Set<int> selectedOptions,
  required List<String> fillInputs,
}) {
  switch (question.type) {
    case PracticeQuestionType.single:
    case PracticeQuestionType.multiple:
      final picked = selectedOptions.toList()..sort();
      final expected = question.correctOptions.toList()..sort();
      return _sameIndices(picked, expected);
    case PracticeQuestionType.judge:
      if (selectedOptions.length != 1 || question.judgeAnswer == null) {
        return false;
      }
      return (selectedOptions.first == 0) == question.judgeAnswer;
    case PracticeQuestionType.fill:
      if (fillInputs.length != question.blanks.length) return false;
      for (var i = 0; i < question.blanks.length; i++) {
        final value = normalizePracticeFill(fillInputs[i]);
        final accepted = question.blanks[i].map(normalizePracticeFill);
        if (!accepted.contains(value)) return false;
      }
      return true;
    case PracticeQuestionType.subjective:
      return false;
  }
}

/// 给结果页/错题 CSV 用的答题文本。
String practiceAnswerDisplay(
  PracticeQuestion question, {
  required Set<int> selectedOptions,
  required List<String> fillInputs,
}) {
  switch (question.type) {
    case PracticeQuestionType.single:
    case PracticeQuestionType.multiple:
      final picked = selectedOptions.toList()..sort();
      return picked.map(practiceOptionLetter).join('');
    case PracticeQuestionType.judge:
      if (selectedOptions.isEmpty) return '';
      return selectedOptions.first == 0 ? '正确' : '错误';
    case PracticeQuestionType.fill:
      return fillInputs.map((e) => e.trim()).join('；');
    case PracticeQuestionType.subjective:
      return '';
  }
}
