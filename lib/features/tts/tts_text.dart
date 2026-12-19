import 'package:html/parser.dart' as html;

import '../cards/cloze.dart';
import '../cards/models.dart';
import '../cards/templates.dart';

/// 把一张卡当前面的内容转成适合朗读的纯文本。
///
/// - basic：正面 / 反面
/// - cloze：未揭示时把目标空读作「空白」，揭示后读完整文本
/// - choice：未作答读题干，作答后读正确选项
/// - custom：按模板字段顺序读所有文本字段（图片/音频字段跳过）
String ttsTextForCard(CardItem card, {required bool answer}) {
  switch (card.modelType) {
    case NoteModelType.basic:
      return normalizeTtsText(answer ? card.back : card.front);
    case NoteModelType.cloze:
      final raw = card.clozeText.isEmpty
          ? (answer ? card.back : card.front)
          : card.clozeText;
      try {
        final template = ClozeTemplate.parse(raw);
        return normalizeTtsText(
          template.render(
            targetOrd: card.ord,
            revealAll: answer,
            placeholder: '空白',
          ),
        );
      } on ClozeParseException {
        // 解析失败不阻断朗读：退化为去掉标记的纯文本。
        return normalizeTtsText(raw.replaceAll(RegExp(r'\{\{c\d+::|\}\}'), ''));
      }
    case NoteModelType.choice:
      if (answer) {
        if (card.choiceOptions.isEmpty) return '';
        final index = card.choiceAnswer.clamp(0, card.choiceOptions.length - 1);
        return normalizeTtsText(card.choiceOptions[index]);
      }
      return normalizeTtsText(card.choiceQuestion);
    case NoteModelType.custom:
      final snapshot = card.templateSnapshot;
      if (snapshot != null) {
        final parts = <String>[];
        for (final field in snapshot.fields) {
          if (field.type != FieldType.text) continue;
          final value = card.templateValues[field.key];
          if (value is String && value.trim().isNotEmpty) parts.add(value);
        }
        return normalizeTtsText(parts.join('，'));
      }
      return normalizeTtsText('${card.front} ${card.back}');
  }
}

/// 去掉卡片里不适合念出来的标记（HTML、LaTeX、代码块、链接、媒体引用）。
String normalizeTtsText(String raw) {
  if (raw.trim().isEmpty) return '';
  var text = raw;
  try {
    final fragment = html.parseFragment(text);
    text = fragment.text ?? text;
  } catch (_) {
    text = text.replaceAll(RegExp(r'<[^>]*>'), ' ');
  }
  text = text.replaceAll(RegExp(r'```[\s\S]*?```'), ' 代码 ');
  text = text.replaceAll(RegExp(r'`[^`]*`'), ' ');
  text = text.replaceAll(RegExp(r'\$\$[\s\S]*?\$\$'), ' 公式 ');
  text = text.replaceAll(RegExp(r'\$[^$\n]{1,120}\$'), ' 公式 ');
  text = text.replaceAll(RegExp(r'\\\[[\s\S]*?\\\]'), ' 公式 ');
  text = text.replaceAll(RegExp(r'\\\([\s\S]*?\\\)'), ' 公式 ');
  text = text.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), ' ');
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\([^)]*\)'),
    (m) => m.group(1) ?? '',
  );
  text = text.replaceAll(RegExp(r'https?://\S+'), ' ');
  text = text.replaceAll(RegExp(r'media:\S+'), ' ');
  text = text.replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '');
  text = text.replaceAll(RegExp(r'\*\*|__'), '');
  text = text.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
  text = text.replaceAll('&nbsp;', ' ');
  return text.trim();
}
