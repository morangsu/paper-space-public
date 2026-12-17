import 'practice_models.dart';

/// 题库浏览/搜索的命中项：保留题目在题库中的原始序号（0 起）。
class PracticeSearchHit {
  const PracticeSearchHit({required this.question, required this.index});

  final PracticeQuestion question;
  final int index;

  int get number => index + 1;
}

/// 按章节、题型、关键词与题号筛选题目。
///
/// - 关键词按空白拆成多个词，全部命中才算命中；大小写不敏感。
/// - 搜索范围为题干、选项、解析、参考答案、评分要点、填空答案、章节、题号。
/// - [locateNumber] 按原始题号（1 起）定位，可与其它条件同时使用。
List<PracticeSearchHit> searchPracticeBank(
  PracticeBank bank, {
  String query = '',
  String? chapter,
  PracticeQuestionType? type,
  int? locateNumber,
}) {
  final tokens = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
  final out = <PracticeSearchHit>[];
  for (var i = 0; i < bank.questions.length; i++) {
    final question = bank.questions[i];
    if (locateNumber != null && i + 1 != locateNumber) continue;
    if (chapter != null && question.chapter != chapter) continue;
    if (type != null && question.type != type) continue;
    if (tokens.isNotEmpty) {
      final haystack = _searchableText(question);
      if (!tokens.every(haystack.contains)) continue;
    }
    out.add(PracticeSearchHit(question: question, index: i));
  }
  return out;
}

String _searchableText(PracticeQuestion q) {
  final buffer = StringBuffer()
    ..writeln(q.id)
    ..writeln(q.chapter)
    ..writeln(q.typeLabel)
    ..writeln(q.stem)
    ..writeln(q.explanation)
    ..writeln(q.referenceAnswer)
    ..writeln(q.correctAnswerDisplay);
  for (final option in q.options) {
    buffer.writeln(option);
  }
  for (final point in q.scoringPoints) {
    buffer.writeln(point);
  }
  for (final blank in q.blanks) {
    for (final accepted in blank) {
      buffer.writeln(accepted);
    }
  }
  return buffer.toString().toLowerCase();
}

/// 解析题号：支持 `12`、`#12`、`第12题`；非法或越界返回 null。
int? parsePracticeQuestionNumber(String input, {required int total}) {
  var text = input.trim();
  if (text.isEmpty) return null;
  text = text.replaceFirst(RegExp(r'^[#＃]'), '');
  text = text.replaceFirst(RegExp(r'^第'), '');
  text = text.replaceFirst(RegExp(r'题$'), '');
  final number = int.tryParse(text.trim());
  if (number == null || number < 1 || number > total) return null;
  return number;
}
