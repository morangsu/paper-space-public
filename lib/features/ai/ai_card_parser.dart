/// 把 AI 回复里的问答对解析成待入库的卡片草稿（契约 §3.5「从文本生成卡」）。
///
/// 为什么需要它：让模型自由发挥再人工逐条「存为卡」太慢。约定一个极简格式
/// （`Q:` / `A:`，也接受中文 `问：` / `答：`），解析成多条草稿，一次入库。
///
/// 设计约束：
/// - **纯 Dart**，不依赖 Flutter，可在隔离区跑、可单测；
/// - **宽容优先**：模型经常加编号、空行、Markdown 加粗，这些都允许；
/// - **宁少勿错**：解析不出来就返回空列表，由 UI 回落到逐条手动存卡，
///   绝不把半截内容当卡片写进去。
library;

/// 一张解析出来的问答卡。
class ParsedCard {
  const ParsedCard({required this.front, required this.back});

  final String front;
  final String back;

  bool get isValid => front.trim().isNotEmpty && back.trim().isNotEmpty;
}

/// 解析结果：成功的卡片 + 被跳过的原因（用于给用户看，而不是静默丢弃）。
class ParsedCards {
  const ParsedCards({required this.cards, required this.skipped});

  final List<ParsedCard> cards;

  /// 看起来像问答但内容为空的条数。
  final int skipped;

  bool get isEmpty => cards.isEmpty;
  int get length => cards.length;
}

const ParsedCards _empty = ParsedCards(cards: [], skipped: 0);

/// 去掉编号、项目符号与 Markdown 强调符号。
///
/// `**Q:**` 去掉 `**` 后会剩 `Q:**`（冒号后还带星号），标记就匹配不上了。
/// 模型很喜欢这种写法，所以要把冒号后残留的星号一起清掉。
String _clean(String line) {
  var s = line.trim();
  s = s.replaceFirst(RegExp(r'^(\d+[.)]|[-*•])\s*'), '');
  s = s.replaceAll('**', '');
  // `**Q:**` 去掉 `**` 后是 `*Q:`，行首还留一个星号。
  s = s.replaceFirst(RegExp(r'^[*_]+'), '');
  // 冒号后残留的强调符（`Q:*` / `Q:**` 这类）。
  s = s.replaceFirst(
    RegExp(r'^((Q|q|问题|问|A|a|答案|答)\s*[:：])\s*[*_]+\s*'),
    r'$1 ',
  );
  return s;
}

/// 解析一行是否以问答标记开头，返回 (是否问题行, 去掉标记后的内容)。
(bool, String) _stripMarker(String line) {
  final s = _clean(line);
  final front = RegExp(r'^(Q|q|问题|问)\s*[:：]\s*');
  final back = RegExp(r'^(A|a|答案|答)\s*[:：]\s*');
  if (front.hasMatch(s)) return (true, s.replaceFirst(front, '').trim());
  if (back.hasMatch(s)) return (false, s.replaceFirst(back, '').trim());
  return (false, '');
}

bool _hasMarker(String line) {
  final s = _clean(line);
  return RegExp(r'^(Q|q|问题|问|A|a|答案|答)\s*[:：]').hasMatch(s);
}

/// 从一段 AI 回复里抽出所有问答对。
///
/// 规则：遇到 Q 行开始一张卡；随后的 A 行成为答案；下一张卡的 Q 行结束上一张。
/// A 之后的连续非标记行并入答案（多行答案很常见）。
ParsedCards parseCardsFromText(String text) {
  if (text.trim().isEmpty) return _empty;

  final cards = <ParsedCard>[];
  var skipped = 0;
  String? front;
  final back = StringBuffer();

  void flush() {
    final f = front?.trim() ?? '';
    final b = back.toString().trim();
    if (f.isEmpty && b.isEmpty) {
      // 什么都没收到，不算跳过。
    } else if (f.isEmpty || b.isEmpty) {
      skipped++;
    } else {
      cards.add(ParsedCard(front: f, back: b));
    }
    front = null;
    back.clear();
  }

  for (final raw in text.split('\n')) {
    if (!_hasMarker(raw)) {
      // 非标记行：只有在已经开了卡（有 front）时才并入答案。
      if (front != null) {
        final line = raw.trim();
        if (line.isNotEmpty) {
          if (back.isNotEmpty) back.write('\n');
          back.write(line);
        }
      }
      continue;
    }
    final (isFront, content) = _stripMarker(raw);
    if (isFront) {
      // 新问题：先结掉上一张。
      flush();
      front = content;
    } else {
      // A 行：只有已经开了卡才算答案，否则当成游离内容忽略。
      if (front != null) {
        if (back.isNotEmpty) back.write('\n');
        back.write(content);
      }
    }
  }
  flush();

  return ParsedCards(cards: cards, skipped: skipped);
}
