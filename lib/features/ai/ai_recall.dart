import '../cards/models.dart';
import 'vector_recall.dart';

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
  // 具名参数不能以下划线开头，所以这里不能用 initializing formal；
  // prefer_initializing_formals 在这条上是误报。
  // ignore: prefer_initializing_formals
  AiRecallService(this._cards, {VectorRecall? vectors}) : _vectors = vectors;

  final CardRepository _cards;

  /// 向量召回（ADR-001 B）。为空表示没接上索引，走原来的关键词路径。
  /// 做成可选注入是为了不把 db 依赖硬塞进这个类——它的单测完全不需要数据库。
  final VectorRecall? _vectors;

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
      if (card == null) continue;
      out.add(RecalledCard(cardId: id, line: render(card)));
    }

    // 2) 语义召回优先：查询为空、或没有当前科目时不做
    //    （避免每次提问都塞一堆无关卡片）。
    final text = query.trim();
    if (text.isEmpty || deckId <= 0) return out;

    final vectors = _vectors;
    if (vectors != null) {
      try {
        final hits = await vectors.topK(
          deckId: deckId,
          query: text,
          k: limit - out.length,
        );
        for (final hit in hits) {
          if (out.length >= limit) break;
          if (!seen.add(hit.cardId)) continue;
          final card = await _cards.findCard(hit.cardId);
          if (card == null) continue;
          out.add(RecalledCard(cardId: card.id, line: render(card)));
        }
        // 向量给了结果就用它，不混关键词——混进来的低相关条目会稀释上下文。
        if (out.isNotEmpty) return out;
      } catch (_) {
        // 有意降级：向量索引/模型不可用时走下面的关键词兜底。
      }
    }

    // 3) 关键词/标签兜底：索引还没建好、模型加载失败、或语义无命中时用。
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
