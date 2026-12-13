/// 填空卡（cloze）解析与渲染（§5.2）。
///
/// 标记语法：`{{cN::答案}}` 或 `{{cN::答案::提示}}`。
/// 规则（附录 C 记录）：
/// - 同一个 `cN` 可以在文本里出现多次，它们在同一条卡片里一起被隐藏/揭示；
/// - `ord` 直接用编号 `N`（与设计文档「每编号生成 ord=N」一致），不重排为 0..n；
/// - 嵌套挖空（答案里再出现 `{{`）不支持，抛 [ClozeParseException]；
/// - 空答案、缺少 `}}`、乱序编号都不是错误（编号只影响排序），但每个编号必须至少有一个非空答案。
///
/// 本文件只做纯字符串计算：不引 Flutter，可在后台 isolate 里跑（导入复用）。
library;

class ClozeParseException implements Exception {
  const ClozeParseException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 一段文本或一个挖空。
sealed class ClozePart {
  const ClozePart();
}

class ClozeTextPart extends ClozePart {
  const ClozeTextPart(this.text);

  final String text;
}

class ClozeBlankPart extends ClozePart {
  const ClozeBlankPart({
    required this.ord,
    required this.answer,
    required this.hint,
  });

  final int ord;
  final String answer;

  /// 空字符串表示没有提示。
  final String hint;
}

/// 解析后的填空模板。
class ClozeTemplate {
  ClozeTemplate._(this.parts, this.ords);

  final List<ClozePart> parts;

  /// 升序去重后的编号列表。
  final List<int> ords;

  bool get hasBlanks => ords.isNotEmpty;

  static final RegExp _open = RegExp(r'\{\{c(\d+)::');

  /// 解析 [source]；失败抛 [ClozeParseException]。
  static ClozeTemplate parse(String source) {
    final parts = <ClozePart>[];
    final ords = <int>{};
    var cursor = 0;

    while (cursor < source.length) {
      final open = _open.firstMatch(source.substring(cursor));
      if (open == null) {
        final rest = source.substring(cursor);
        if (rest.contains('{{')) {
          throw const ClozeParseException('挖空标记格式错误：应写成 {{c1::答案}}');
        }
        if (rest.isNotEmpty) {
          parts.add(ClozeTextPart(rest));
        }
        break;
      }

      final start = cursor + open.start;
      if (start > cursor) {
        parts.add(ClozeTextPart(source.substring(cursor, start)));
      }

      final ord = int.parse(open.group(1)!);
      final contentStart = cursor + open.end;
      final close = source.indexOf('}}', contentStart);
      if (close < 0) {
        throw const ClozeParseException('挖空没有闭合：缺少 }}');
      }
      final content = source.substring(contentStart, close);
      if (content.contains('{{')) {
        throw const ClozeParseException('不支持嵌套挖空，请把内层标记去掉');
      }

      final separator = content.indexOf('::');
      final answer = (separator < 0 ? content : content.substring(0, separator))
          .trim();
      final hint = separator < 0 ? '' : content.substring(separator + 2).trim();
      if (answer.isEmpty) {
        throw ClozeParseException('第 c$ord 个挖空没有答案');
      }

      ords.add(ord);
      parts.add(ClozeBlankPart(ord: ord, answer: answer, hint: hint));
      cursor = close + 2;
    }

    if (ords.isEmpty) {
      throw const ClozeParseException('没有找到挖空，请至少写一个 {{c1::答案}}');
    }
    final sorted = ords.toList()..sort();
    return ClozeTemplate._(List.unmodifiable(parts), List.unmodifiable(sorted));
  }

  /// 正面：隐藏 [targetOrd] 对应的空（显示 `[提示]` 或 `[...]`），其余空正常显示答案。
  /// 背面：全部显示答案。
  String render({
    required int targetOrd,
    bool revealAll = false,
    String placeholder = '[...]',
  }) {
    final buffer = StringBuffer();
    for (final part in parts) {
      switch (part) {
        case ClozeTextPart(:final text):
          buffer.write(text);
        case ClozeBlankPart(:final ord, :final answer, :final hint):
          if (!revealAll && ord == targetOrd) {
            buffer.write(hint.isEmpty ? placeholder : '[$hint]');
          } else {
            buffer.write(answer);
          }
      }
    }
    return buffer.toString();
  }

  /// 去掉全部标记、保留全部答案的纯文本（用于去重键与搜索）。
  String get fullText => render(targetOrd: ords.first, revealAll: true);
}
