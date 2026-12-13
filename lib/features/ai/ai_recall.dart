import '../cards/models.dart';

/// 一条召回结果：卡片 id + 已经排好版、可直接塞进 system 提示的一行文本。
class RecalledCard {
  const RecalledCard({required this.cardId, required this.line});

  final int cardId;
  final String line;
}

/// 本地检索召回（ADR-001 决策 B）。
///
/// v2 口径：**关键词 + 标签**，不发网络、不用向量；bge 真推理留 v2.1。
/// 召回顺序固定：用户显式带进会话的卡（pinned）在前，关键词命中在后；
/// 预算裁剪由 [planAiContext] 的 `recall` 额度负责，这里只负责「挑哪些」。
class AiRecallService {
  AiRecallService(this._cards);

  final CardRepository _cards;

  Future<List<RecalledCard>> recall({
    required int deckId,
    required String query,
    List<int> pinnedCardIds = const [],
    int limit = 5,
  }) async {
    final out = <RecalledCard>[];
    final seen = <int>{};

    // 1) 显式带进来的卡：无条件带上，不看关键词是否命中。
    for (final id in pinnedCardIds) {
      if (out.length >= limit) break;
      if (!seen.add(id)) continue;
      final card = await _cards.findCard(id);
      if (card == null || card.isChoice && card.choiceQuestion.isEmpty)
        continue;
      out.add(RecalledCard(cardId: id, line: render(card)));
    }

    // 2) 关键词/标签召回：查询为空、或没有当前科目时不做
    //    （避免每次提问都塞一堆无关卡片）。
    final text = query.trim();
    if (text.isEmpty || deckId <= 0) return out;
    final hits = await _cards.listCards(deckId: deckId, query: text);
    for (final card in hits) {
      if (out.length >= limit) break;
      if (!seen.add(card.id)) continue;
      out.add(RecalledCard(cardId: card.id, line: render(card)));
    }
    return out;
  }

  /// 卡片 → 一行给模型看的文本：正面 + 背面（背面截断，长答案不该吃光召回预算）。
  static String render(CardItem card) {
    final front = _tidy(
      card.front.isNotEmpty
          ? card.front
          : (card.isChoice ? card.choiceQuestion : card.clozeText),
    );
    final back = _tidy(card.back.isNotEmpty ? card.back : card.clozeText);
    final tags = card.tags.isEmpty ? '' : '　标签：${card.tags.join("、")}';
    if (back.isEmpty || back == front) return 'Q：$front$tags';
    return 'Q：$front　A：$back$tags';
  }

  static String _tidy(String raw) {
    final flat = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.length <= 160) return flat;
    return '${flat.substring(0, 160)}…';
  }
}
