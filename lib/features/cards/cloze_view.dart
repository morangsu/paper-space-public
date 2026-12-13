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
            if (hint.isNotEmpty) {
              spans.add(TextSpan(text: '[$hint]', style: placeholder));
            } else {
              // 契约 §7.6：横线宽度按答案字数（上限 9em）；答案 > 6 字符时
              // 横线保持最大长度，答案在下方（背面区）展示。
              spans.add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: _ClozeUnderline(
                    length: answer.length,
                    fontSize: base.fontSize ?? 17,
                    color: t.colors.accentStrong,
                  ),
                ),
              );
            }
          } else {
            spans.add(
              TextSpan(
                text: answer,
                style: ord == targetOrd ? highlight : base,
              ),
            );
          }
      }
    }
    return Text.rich(TextSpan(children: spans));
  }
}

/// 填空横线：宽度 = 答案字数 × 0.62em，上限 9em（契约 §7.6）。
class _ClozeUnderline extends StatelessWidget {
  const _ClozeUnderline({
    required this.length,
    required this.fontSize,
    required this.color,
  });

  /// 答案字符数。
  final int length;
  final double fontSize;
  final Color color;

  /// 超过这个字数就不再加宽（改用下方展示答案）。
  static const int maxWidthChars = 9;

  @override
  Widget build(BuildContext context) {
    final chars = length.clamp(2, maxWidthChars);
    final width = chars * fontSize * 0.62;
    // WidgetSpan 不支持零高度：用「一个不可见字符 + 下边框」画出横线，
    // 行高跟着正文走，所以显示答案前后题目 y 不变。
    return Container(
      width: width,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: color.withValues(alpha: 0.55), width: 1.4),
        ),
      ),
      child: Text('\u00A0', style: TextStyle(fontSize: fontSize, height: 1.0)),
    );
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
