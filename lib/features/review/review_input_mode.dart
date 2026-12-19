import 'package:material_ui/material_ui.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../../core/theme/tokens.dart';
import '../cards/cloze.dart';
import '../cards/dedupe.dart' show stripHtml;
import '../cards/models.dart';
import '../cards/templates.dart';
import '../tts/tts_text.dart';

/// 复习输入模式（v3.24）。
///
/// - [normal]：原有流程（看题面 → 显示答案 → 评分）；
/// - [dictation]：默写，看题面输入答案后核对；
/// - [listening]：听写，听 TTS 输入内容后核对（需要先启用朗读）。
///
/// 模式只改变输入方式，**不改变 FSRS 评分**：核对结果只提示，最终仍由用户
/// 在四档里自己评分，避免把「答案比对」误当成调度信号。
enum ReviewInputMode {
  normal('normal', '普通', '显示题面，翻面后按四档评分'),
  dictation('dictation', '默写', '看题面，输入答案后核对'),
  listening('listening', '听写', '听语音，输入听到的内容后核对');

  const ReviewInputMode(this.wire, this.label, this.description);

  final String wire;
  final String label;
  final String description;

  static ReviewInputMode fromWire(String? raw) {
    for (final mode in values) {
      if (mode.wire == raw) return mode;
    }
    return ReviewInputMode.normal;
  }

  bool get isDictation => this != ReviewInputMode.normal;

  bool get usesAudio => this == ReviewInputMode.listening;

  IconData get icon => switch (this) {
    ReviewInputMode.normal => Icons.menu_book_outlined,
    ReviewInputMode.dictation => Icons.edit_note_outlined,
    ReviewInputMode.listening => Icons.headphones_outlined,
  };
}

/// 一张卡在默写/听写模式下的题面、答案与语音文本。
class DictationContent {
  const DictationContent({
    required this.card,
    required this.prompt,
    required this.answer,
    required this.speechText,
    required this.answerLabel,
  });

  final CardItem card;

  /// 默写时展示的题面（听写时不展示，只播 [speechText]）。
  final String prompt;

  /// 期望输入并用于比对的答案（保留原始字符，便于展示）。
  final String answer;

  /// 听写时朗读的文本（已清理 HTML/LaTeX 等标记）。
  final String speechText;

  /// 答案面名称，如「反面答案」「空白」。
  final String answerLabel;

  bool get hasPrompt => prompt.trim().isNotEmpty;

  bool get canListen => speechText.trim().isNotEmpty;
}

/// 把卡片映射成默写/听写内容；没有可输入的文字答案时返回 null。
///
/// 规则刻意保持确定、可预测：
/// - basic：题面 = 正面，答案 = 反面；听写朗读反面。
/// - cloze：题面 = 隐藏目标空的原文，答案 = 目标空；听写朗读完整原文。
/// - choice：题面 = 题干（不展示选项），答案 = 正确选项；听写朗读正确选项。
/// - custom：答案 = 最后一个非空文本字段；其余文本字段作为题面。
DictationContent? dictationForCard(CardItem card) {
  switch (card.modelType) {
    case NoteModelType.basic:
      final answer = _displayText(card.back);
      if (answer.isEmpty) return null;
      return DictationContent(
        card: card,
        prompt: _displayText(card.front),
        answer: answer,
        speechText: normalizeTtsText(card.back),
        answerLabel: '反面答案',
      );
    case NoteModelType.cloze:
      if (card.clozeText.isEmpty) return null;
      try {
        final template = ClozeTemplate.parse(card.clozeText);
        String? target;
        for (final part in template.parts) {
          if (part is ClozeBlankPart && part.ord == card.ord) {
            target = part.answer;
            break;
          }
        }
        final answer = _displayText(target ?? '');
        if (answer.isEmpty) return null;
        return DictationContent(
          card: card,
          prompt: _displayText(
            template.render(targetOrd: card.ord, placeholder: '____'),
          ),
          answer: answer,
          speechText: normalizeTtsText(
            template.render(targetOrd: card.ord, revealAll: true),
          ),
          answerLabel: '空白',
        );
      } on ClozeParseException {
        return null;
      }
    case NoteModelType.choice:
      if (card.choiceOptions.isEmpty) return null;
      final index = card.choiceAnswer.clamp(0, card.choiceOptions.length - 1);
      final answer = _displayText(card.choiceOptions[index]);
      if (answer.isEmpty) return null;
      return DictationContent(
        card: card,
        prompt: _displayText(card.choiceQuestion),
        answer: answer,
        speechText: normalizeTtsText(answer),
        answerLabel: '正确选项',
      );
    case NoteModelType.custom:
      final snapshot = card.templateSnapshot;
      if (snapshot == null) return null;
      final textFields = <({TemplateField field, String value})>[];
      for (final field in snapshot.fields) {
        final raw = card.templateValues[field.key] ?? '';
        if (raw.trim().isEmpty) continue;
        // 自定义模板无法可靠判断图片/音频是题面还是答案，含媒体时退回普通模式，
        // 避免默写/听写只显示文字而漏掉真正的问题。
        if (field.type != FieldType.text) return null;
        final value = _displayText(raw);
        if (value.isEmpty) continue;
        textFields.add((field: field, value: value));
      }
      if (textFields.isEmpty) return null;
      final answer = textFields.last.value;
      final prompt = textFields
          .take(textFields.length - 1)
          .map((item) => item.value)
          .join('\n');
      return DictationContent(
        card: card,
        prompt: prompt,
        answer: answer,
        speechText: normalizeTtsText(
          card.templateValues[textFields.last.field.key] ?? '',
        ),
        answerLabel: '文本答案',
      );
  }
}

String _displayText(String raw) => stripHtml(raw).trim();

/// 答案比对用的归一化：全半角、大小写、空白与常见标点都不敏感。
///
/// 不删除运算符和数字中的小数点，避免把「3.14」和「314」误判为相同；
/// 中文/英文常见句读会去掉，适合默写/听写这种听写式输入。
String normalizeDictationAnswer(String input) {
  var text = stripHtml(input);
  text = unorm.nfkc(text).toLowerCase();
  text = text.replaceAll('\u00A0', ' ');
  // 中英文句读去掉；数字中的小数点先保护起来，避免 3.14 与 314 被当成相同。
  text = text.replaceAllMapped(
    RegExp(r'(\d)\.(\d)'),
    (m) => '${m[1]}\u0000DOT\u0000${m[2]}',
  );
  text = text.replaceAll(RegExp(r'[，,。；;：:！!？?、]'), '');
  text = text.replaceAll('\u0000DOT\u0000', '.');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text;
}

bool dictationMatches(String input, String answer) {
  final normalizedInput = normalizeDictationAnswer(input);
  final normalizedAnswer = normalizeDictationAnswer(answer);
  return normalizedInput.isNotEmpty && normalizedInput == normalizedAnswer;
}

/// 复习页/混合复习页共用的模式选择弹层。
Future<ReviewInputMode?> showReviewInputModePicker(
  BuildContext context, {
  required ReviewInputMode current,
  required bool ttsEnabled,
}) {
  return showModalBottomSheet<ReviewInputMode>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final t = PaperTheme.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '复习输入模式',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '模式只改变输入方式，最后仍由你在四档里评分。',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const SizedBox(height: 8),
              for (final mode in ReviewInputMode.values)
                ListTile(
                  key: ValueKey('review-mode-${mode.wire}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(mode.icon, size: 20),
                  title: Text(mode.label),
                  subtitle: Text(
                    mode == ReviewInputMode.listening && !ttsEnabled
                        ? '需先在「设置 → 朗读与听写」中启用朗读'
                        : mode.description,
                    style: TextStyle(fontSize: 11, color: t.colors.hint),
                  ),
                  enabled: mode != ReviewInputMode.listening || ttsEnabled,
                  trailing: mode == current
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: t.colors.accentStrong,
                        )
                      : null,
                  onTap: () => Navigator.pop(sheetContext, mode),
                ),
            ],
          ),
        ),
      );
    },
  );
}
