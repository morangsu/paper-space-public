import 'ai_repository.dart';

/// AI 上下文预算（ADR-001 决策 A）：纯 Dart、可单测、不发网络请求。
///
/// 单位是**估算 token**：中文约 1 字 ≈ 1 token，英文约 4 字符 ≈ 1 token。
/// 这里不做精确分词（各模型分词器不同），只保证「不会无限增长」且**裁剪可见**。
class AiContextBudget {
  const AiContextBudget({
    this.prompt = 2000,
    this.memory = 1000,
    this.recall = 3000,
    this.history = 6000,
    this.singleUserMessage = 4000,
  });

  /// 会话提示词上限。
  final int prompt;

  /// 记忆条目上限。
  final int memory;

  /// 检索召回卡片上限。
  final int recall;

  /// 对话历史上限。
  final int history;

  /// 单条用户消息上限（超长提示分块，不静默截断）。
  final int singleUserMessage;

  /// 合计上限（ADR-001：12k）。
  int get total => prompt + memory + recall + history;

  static const defaults = AiContextBudget();
}

/// 估算文本 token 数：中日韩字符按 1，其余按 4 字符 = 1。
int estimateTokens(String text) {
  if (text.isEmpty) return 0;
  var cjk = 0;
  var other = 0;
  for (final rune in text.runes) {
    // CJK 统一表意文字 + 假名 + 全角标点都按 1 token。
    final isCjk =
        (rune >= 0x3040 && rune <= 0x30FF) || // 假名
        (rune >= 0x3400 && rune <= 0x4DBF) || // 扩展 A
        (rune >= 0x4E00 && rune <= 0x9FFF) || // 基本汉字
        (rune >= 0xF900 && rune <= 0xFAFF) || // 兼容汉字
        (rune >= 0xFF00 && rune <= 0xFFEF); // 全角
    if (isCjk) {
      cjk++;
    } else {
      other++;
    }
  }
  return cjk + (other / 4).ceil();
}

/// 一段上下文的分段结果：发出去的那一份 + 被裁掉的消息 id（用于「已省略 N 条」）。
class AiContextPlan {
  const AiContextPlan({
    required this.prompt,
    required this.memories,
    required this.recalledCards,
    required this.history,
    required this.trimmedMessageIds,
    required this.totalTokens,
  });

  final String prompt;

  /// 按「全局在前」拼好的记忆文本。
  final String memories;

  /// 召回卡片摘要（正面/背面各截断）。
  final List<String> recalledCards;

  /// 保留的对话历史（时间正序）。
  final List<AiMessage> history;

  /// 被裁掉的消息 id（本地仍保留全文）。
  final List<int> trimmedMessageIds;

  final int totalTokens;

  bool get hasTrimmed => trimmedMessageIds.isNotEmpty;
}

/// 按预算组装一次请求的上下文（ADR-001）。
///
/// 裁剪顺序：**先裁历史**，不裁提示词与记忆（后两者是用户显式设定）。
/// 历史保留「最近 N 条连续的」，一旦遇到放不下就停，保证留下的是一段连续对话，
/// 不会出现「中间断层」这种比直接截断更糟的结果。
AiContextPlan planAiContext({
  required String sessionPrompt,
  required List<AiMemory> memories,
  required List<String> recalledCards,
  required List<AiMessage> messages,
  AiContextBudget budget = AiContextBudget.defaults,
  bool globalMemoryEnabled = true,
  int? modelLimitTokens,
}) {
  // 1) 提示词：超出就硬截到上限（提示词是用户显式写的，宁可截断也不整段丢）。
  final prompt = _clampTokens(sessionPrompt, budget.prompt);

  // 2) 记忆：全局在前、仅启用项，超出后按顺序丢弃靠后的。
  final buffer = StringBuffer();
  var used = 0;
  final enabled = memories.where((m) => m.enabled).toList()
    ..sort((a, b) {
      if (a.scope != b.scope) return a.scope == AiMemoryScope.global ? -1 : 1;
      return a.createdAt.compareTo(b.createdAt);
    });
  for (final m in enabled) {
    if (m.scope == AiMemoryScope.global && !globalMemoryEnabled) continue;
    final line = '${m.title}：${m.content}';
    final cost = estimateTokens(line);
    if (used + cost > budget.memory) break;
    buffer.writeln(line);
    used += cost;
  }
  final memoriesText = buffer.toString().trimRight();

  // 3) 召回卡片：超出预算就少放几张（不是截断单张内容）。
  final recall = <String>[];
  var recallUsed = 0;
  for (final card in recalledCards) {
    final cost = estimateTokens(card);
    if (recallUsed + cost > budget.recall) break;
    recall.add(card);
    recallUsed += cost;
  }

  // 4) 历史：**从最新往回取连续的一段**；放不下就停，剩下的记为已裁剪。
  final historyBudget = modelLimitTokens == null
      ? budget.history
      : (budget.history < modelLimitTokens ? budget.history : modelLimitTokens);
  final kept = <AiMessage>[];
  final trimmed = <int>[];
  var historyUsed = 0;
  for (var i = messages.length - 1; i >= 0; i--) {
    final m = messages[i];
    final cost = estimateTokens(m.content);
    if (historyUsed + cost > historyBudget) {
      // 从这条起（更早的）全部算裁剪；保持连续。
      for (var j = i; j >= 0; j--) {
        trimmed.insert(0, messages[j].id);
      }
      break;
    }
    kept.insert(0, m);
    historyUsed += cost;
  }

  return AiContextPlan(
    prompt: prompt,
    memories: memoriesText,
    recalledCards: recall,
    history: kept,
    trimmedMessageIds: trimmed,
    totalTokens: estimateTokens(prompt) +
        used +
        recallUsed +
        historyUsed,
  );
}

/// 超长用户消息按段切开（ADR-001：分块，不静默截断）。
List<String> splitLongUserMessage(
  String content, {
  int maxTokens = 4000,
}) {
  if (estimateTokens(content) <= maxTokens) return [content];
  // 按段落切，段落本身也超长就按字符硬切。
  final chunks = <String>[];
  final buffer = StringBuffer();
  var used = 0;
  void flush() {
    if (buffer.isEmpty) return;
    chunks.add(buffer.toString());
    buffer.clear();
    used = 0;
  }

  for (final para in content.split('\n')) {
    final cost = estimateTokens('$para\n');
    if (used + cost > maxTokens) flush();
    if (estimateTokens(para) > maxTokens) {
      // 单段超长：按字符数硬切（中文 1 字 1 token，英文 4 字符 1 token）。
      final maxChars = maxTokens * 2;
      for (var i = 0; i < para.length; i += maxChars) {
        chunks.add(para.substring(i, (i + maxChars).clamp(0, para.length)));
      }
      continue;
    }
    buffer.writeln(para);
    used += cost;
  }
  flush();
  return chunks.isEmpty ? [content] : chunks;
}

String _clampTokens(String text, int maxTokens) {
  if (estimateTokens(text) <= maxTokens) return text;
  // 按 rune 从尾部截断，避免把代理对切成半个字符。
  final runes = text.runes.toList();
  var keep = runes.length;
  while (keep > 0 && estimateTokens(String.fromCharCodes(runes.take(keep))) > maxTokens) {
    keep -= 1;
  }
  return String.fromCharCodes(runes.take(keep));
}
