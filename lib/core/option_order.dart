import 'dart:convert';
import 'dart:math';

/// 选项显示顺序的纯函数工具。
///
/// 练习与复习共用同一套规则：只改变显示顺序，不改变题目存储里
/// `options` / `correctOptions` / `choiceAnswer` 的原始下标含义。
/// 历史、错题本、CSV、打印答案仍使用原始顺序字母。

/// 选项是否依赖原顺序。命中时不做随机化，避免「以上都对」等语义被改变。
///
/// 这里刻意偏保守：宁可少随机一题，也不把题意改掉。
bool optionOrderIsSensitive(List<String> options) {
  for (final raw in options) {
    final text = raw.trim();
    if (text.isEmpty) continue;
    final lower = text.toLowerCase();
    if (text.contains('以上') ||
        text.contains('上述') ||
        text.contains('前述') ||
        text.contains('以上选项')) {
      return true;
    }
    if (RegExp(r'(^|[^不])(都对|都错|都正确|都错误|均正确|均错误|全对|全错|全都正确|全都错误)')
        .hasMatch(text)) {
      return true;
    }
    if (RegExp(r'(都不对|都不正确|均不对|均不正确|全不对|全不正确|都不对)').hasMatch(text)) {
      return true;
    }
    if (RegExp(
      r'all of the above|none of the above|both of the above|neither of the above|all of these|none of these',
      caseSensitive: false,
    ).hasMatch(lower)) {
      return true;
    }
    // “A 和 B”“A、B”这类答案引用其它选项字母，顺序一变就错了。
    if (RegExp(r'(^|[^a-z])(选项\s*)?[a-h](\s*[、,，和与及/&]\s*[a-h])+')
        .hasMatch(lower)) {
      return true;
    }
  }
  return false;
}

/// 稳定字符串种子（FNV-1a 32 位）。
///
/// 不用 String.hashCode：它不保证跨重启/跨平台稳定，
/// 而断点续刷和复习恢复需要同一题重新算出同一顺序。
int stableOptionSeed(String value) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(value)) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// 计算出题目的显示顺序：返回值是显示位置 → 原始选项下标。
///
/// [seed] 必须在本轮会话内稳定（例如题目 id + 会话种子）。
List<int> optionDisplayOrder({
  required List<String> options,
  required String seed,
  required bool enabled,
}) {
  final identity = List<int>.generate(options.length, (i) => i);
  if (!enabled || options.length < 2 || optionOrderIsSensitive(options)) {
    return identity;
  }
  final order = List<int>.of(identity);
  order.shuffle(Random(stableOptionSeed(seed) & 0x7FFFFFFF));
  return order;
}

/// 显示顺序 → 原始下标的判定辅助：找到某个显示位置对应的原始下标。
///
/// 因为 [optionDisplayOrder] 返回的就是「显示位置 → 原始下标」，
/// 直接按下标取即可；留此函数让调用点语义更清楚。
int originalOptionAt(List<int> displayOrder, int displayIndex) =>
    displayOrder[displayIndex];
