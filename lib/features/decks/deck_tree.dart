import 'models.dart';

/// 科目树（v3.3 契约 §2.13 / §2.14）。
///
/// 层级固定 **2 层**（父 + 子），不做无限嵌套：`parent_id` 只认「父」，
/// 父自己必须是根。三层及以上在库里是写不进去的，见 DeckTree.of 的规范化。
///
/// 为什么是独立类而不是往 Deck 上加 children：页面要「按树取子级」「算子树 id」
/// 「拼路径标签」这些**组合**信息，塞回 Deck 会让它同时当一个实体和一棵树。
class DeckTree {
  DeckTree._(this.decks, this.children, this.rootIds);

  /// 按 created_at 升序的全部未删科目。
  final List<Deck> decks;

  /// 父 id → 直接子级（已按 created_at 升序）。根科目的键不存在。
  final Map<int, List<Deck>> children;

  /// 根科目 id（父为空的那些），顺序与 [decks] 中的出现顺序一致。
  final List<int> rootIds;

  static final empty = DeckTree._(const [], const {}, const []);

  factory DeckTree.of(List<Deck> decks) {
    final byId = {for (final deck in decks) deck.id: deck};
    final children = <int, List<Deck>>{};
    final rootIds = <int>[];
    for (final deck in decks) {
      final parent = deck.parentId;
      // 父不存在（父被删/脏数据）或父自己也挂在别人下面时，一律当根处理：
      // 契约只允许 2 层，把三层压平比在 UI 里画出个点不开的孤儿安全。
      final effectiveParent =
          parent == null || parent == deck.id || !byId.containsKey(parent)
          ? null
          : (byId[parent]!.parentId == null ? parent : null);
      if (effectiveParent == null) {
        rootIds.add(deck.id);
      } else {
        (children[effectiveParent] ??= <Deck>[]).add(deck);
      }
    }
    return DeckTree._(decks, children, rootIds);
  }

  Deck? byId(int? id) {
    if (id == null) return null;
    for (final deck in decks) {
      if (deck.id == id) return deck;
    }
    return null;
  }

  /// 根科目列表（科目页的顶层行）。
  List<Deck> get roots => [for (final id in rootIds) byId(id)!];

  List<Deck> childrenOf(int id) => children[id] ?? const <Deck>[];

  int childCount(int id) => childrenOf(id).length;

  bool isLeaf(int id) => childrenOf(id).isEmpty;

  /// 子树 id（含自身）。**取卡范围的唯一口径**：
  /// 选父科目时子科目的卡一起进来（契约 §2.13 决策 A 第 1 条）。
  List<int> subtreeIds(int id) => [id, for (final child in childrenOf(id)) child.id];

  /// 多个节点的子树并集，去重且保持传入顺序。
  List<int> unionSubtree(Iterable<int> ids) {
    final out = <int>[];
    final seen = <int>{};
    for (final id in ids) {
      for (final each in subtreeIds(id)) {
        if (seen.add(each)) out.add(each);
      }
    }
    return out;
  }

  /// 全部科目 id（含子级），按树序（父在前、其子紧随）。
  List<int> get allIdsInTreeOrder => [
    for (final root in roots) ...[root.id, for (final child in childrenOf(root.id)) child.id],
  ];

  bool isRoot(int id) {
    final deck = byId(id);
    return deck != null && deck.parentId == null;
  }
}

/// 科目路径（用于「当前在哪一科」的副标题）。
///
/// 父：「日语 N2（全部）」；子：「日语 N2 › 语法」；无：null。
String deckScopeLabel(DeckTree tree, int? selectedId) {
  if (selectedId == null) return '全部科目';
  final deck = tree.byId(selectedId);
  if (deck == null) return '全部科目';
  final parentId = deck.parentId;
  if (parentId == null) return '${deck.name}（全部）';
  final parent = tree.byId(parentId);
  if (parent == null) return deck.name;
  return '${parent.name} › ${deck.name}';
}

/// 单行显示用的短名：子科目带上父名，父科目只写自己。
///
/// 卡片所属科目、结算页、AI 会话里的科目胶囊都用它——
/// 「语法」单看不知道是哪个父的，加一行父名比多一层缩进省地方。
String deckDisplayName(DeckTree tree, int deckId) {
  final deck = tree.byId(deckId);
  if (deck == null) return '科目';
  final parent = tree.byId(deck.parentId);
  return parent == null ? deck.name : '${parent.name} › ${deck.name}';
}

/// 科目行的副标题：父级给「含 N 个子科目」，子级给「属于 X」。
String? deckSubtitle(DeckTree tree, Deck deck) {
  if (deck.parentId != null) {
    final parent = tree.byId(deck.parentId);
    return parent == null ? null : '属于 ${parent.name}';
  }
  final count = tree.childCount(deck.id);
  return count == 0 ? null : '含 $count 个子科目';
}

/// 把 [ids] 拼成 `IN (?, ?, …)` 的占位串；空表返回 NULL 语义的 `(NULL)`。
///
/// 用 `(NULL)` 而不是要调用方特判：`deck_id IN (NULL)` 恒假，
/// 正好表达「这个范围里没有科目」，不会因为忘了判空变成全库查询。
String deckScopePlaceholders(List<int> ids) =>
    ids.isEmpty ? '(NULL)' : '(${List.filled(ids.length, '?').join(', ')})';
