import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'cloze.dart';
import 'models.dart';

/// 填空卡渲染（复习页 / 卡片详情共用）。
///
/// - 正面（`showAnswer == false`）：目标空显示 `[提示]` 或 `[...]`，其余空正常显示答案；
/// - 背面（`showAnswer == true`）：全部答案显示，目标空用珊瑚色底高亮。
class ClozeRichText extends StatelessWidget {
  const ClozeRichText({
    super.key,
    required this.template,
    required this.targetOrd,
    required this.showAnswer,
    this.baseStyle,
    this.placeholderText = '[...]',
  });

  final ClozeTemplate template;
  final int targetOrd;
  final bool showAnswer;
  final TextStyle? baseStyle;
  final String placeholderText;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final base = baseStyle ?? const TextStyle(fontSize: 17, height: 1.8);
    final placeholder = base.copyWith(
      color: t.colors.accentStrong,
      backgroundColor: t.colors.accentSoft,
      fontWeight: FontWeight.w600,
    );
    final highlight = base.copyWith(
      color: t.colors.accentStrong,
      backgroundColor: t.colors.accentSoft,
      fontWeight: FontWeight.w600,
    );

    final spans = <InlineSpan>[];
    for (final part in template.parts) {
      switch (part) {
        case ClozeTextPart(:final text):
          spans.add(TextSpan(text: text, style: base));
        case ClozeBlankPart(:final ord, :final answer, :final hint):
          if (!showAnswer && ord == targetOrd) {
            spans.add(TextSpan(text: hint.isEmpty ? placeholderText : '[$hint]', style: placeholder));
          } else {
            spans.add(TextSpan(text: answer, style: ord == targetOrd ? highlight : base));
          }
      }
    }
    return Text.rich(TextSpan(children: spans));
  }
}

/// 正反面卡直接显示文本；填空卡按 ord 渲染隐藏/高亮目标空。
/// 历史脏数据解析失败时退回 [CardItem.front]/[CardItem.back] 纯文本。
class ClozeAwareText extends StatelessWidget {
  const ClozeAwareText({
    super.key,
    required this.card,
    required this.showAnswer,
    this.style,
  });

  final CardItem card;
  final bool showAnswer;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (card.clozeText.isNotEmpty) {
      try {
        return ClozeRichText(
          template: ClozeTemplate.parse(card.clozeText),
          targetOrd: card.ord,
          showAnswer: showAnswer,
          baseStyle: style,
        );
      } on ClozeParseException {
        // 落到纯文本分支
      }
    }
    return Text(showAnswer ? card.back : card.front, style: style);
  }
}
