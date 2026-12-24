import 'practice_models.dart';

/// 生成“复制本题”的纯文本；不包含答案、解析和图片内容。
///
/// [optionOrder] 是选项的当前显示顺序（显示位置 -> 原始下标）；不传时按原始顺序。
String practiceQuestionCopyText(
  PracticeQuestion question, {
  int? number,
  List<int>? optionOrder,
}) {
  final buffer = StringBuffer();
  if (number != null && number > 0) {
    buffer.writeln('第 $number 题');
  }
  buffer.writeln('【${question.typeLabel}】${question.chapter}');
  buffer.writeln(question.stem);
  if (question.type == PracticeQuestionType.judge && question.options.isEmpty) {
    buffer.writeln('A. 正确');
    buffer.writeln('B. 错误');
  } else if (question.type.isChoice) {
    final count = question.options.length;
    final order = optionOrder != null && optionOrder.length == count
        ? optionOrder
        : [for (var i = 0; i < count; i++) i];
    for (var display = 0; display < order.length; display++) {
      final index = order[display];
      if (index < 0 || index >= count) continue;
      final letter = String.fromCharCode('A'.codeUnitAt(0) + display);
      buffer.writeln('$letter. ${question.options[index]}');
    }
  }
  if (question.type == PracticeQuestionType.fill) {
    buffer.writeln('（填空 ${question.blanks.length} 空）');
  }
  if (question.images.isNotEmpty) {
    buffer.writeln('（本题含图片，文本复制不包含图片）');
  }
  return buffer.toString().trim();
}
