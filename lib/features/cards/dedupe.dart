import 'package:crypto/crypto.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'cloze.dart';

/// §6.3 去重规范化管线（顺序固定）：
/// HTML 剥离与实体解码 → Unicode NFC → 空白折叠 → 大小写折叠 → 字段固定顺序拼接 → SHA-256。
String dedupeKey({required String front, required String back}) {
  final normalizedFront = _normalize(front);
  final normalizedBack = _normalize(back);
  final payload = '$normalizedFront\u0000$normalizedBack';
  return sha256.convert(payload.codeUnits).toString();
}

/// 填空卡的去重键：先把标记展开成纯答案文本，再走同一条规范化管线。
String clozeDedupeKey(String text) {
  String plain;
  try {
    plain = ClozeTemplate.parse(text).fullText;
  } on ClozeParseException {
    plain = text;
  }
  return dedupeKey(front: plain, back: '');
}

/// 选择题的去重键：题干 + 选项序列（顺序影响正确项，因此按原顺序拼接）。
String choiceDedupeKey({required String question, required List<String> options}) {
  return dedupeKey(front: question, back: options.join('\u0001'));
}

/// 按字段内容选一条去重键（basic / cloze / choice），供恢复与同步共用。
String noteDedupeKey(Map<String, dynamic> fields) {
  if (fields.containsKey('text')) {
    return clozeDedupeKey((fields['text'] as String?) ?? '');
  }
  if (fields.containsKey('question')) {
    return choiceDedupeKey(
      question: (fields['question'] as String?) ?? '',
      options: ((fields['options'] as List?) ?? const []).cast<String>(),
    );
  }
  return dedupeKey(
    front: (fields['front'] as String?) ?? '',
    back: (fields['back'] as String?) ?? '',
  );
}

String _normalize(String input) {
  final plain = stripHtml(input);
  final nfc = unorm.nfc(plain);
  final collapsed = nfc.replaceAll(RegExp(r'\s+'), ' ').trim();
  return collapsed.toLowerCase();
}

/// 把导入内容里的 HTML 降级为纯文本：实体解码 + 标签剥离。
/// V1 卡片只存纯文本，避免把不可信 HTML 渲染进 UI（§6.3/§6.4 的清洗边界）。
String stripHtml(String input) {
  if (!input.contains('<') && !input.contains('&')) return input;
  final fragment = html.parseFragment(input);
  _dropUnsafeNodes(fragment);
  return fragment.text ?? '';
}

void _dropUnsafeNodes(DocumentFragment fragment) {
  for (final node in fragment.querySelectorAll('script, style, iframe, object, embed')) {
    node.remove();
  }
}

/// 判断一段文本是否含媒体引用（导入时这类条目直接跳过并计入报告）。
bool containsMediaReference(String text) {
  final lower = text.toLowerCase();
  return lower.contains('<img') ||
      lower.contains('<audio') ||
      lower.contains('<video') ||
      lower.contains('[sound:') ||
      lower.contains('[image:');
}
