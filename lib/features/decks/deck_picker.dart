import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'deck_tree.dart';
import 'models.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

enum DeckPickKind { deck, all, none }

/// 科目树形选择器（v3.3 契约 §2.14「选择器：树形弹层，可选父或子」）。
///
/// 统计 / 卡库移动 / 复习切换科目 / 总览切换科目 全走这一个弹层：
/// 四处各写一套的话，「父项显示（全部）、子项显示父 › 子」这种细节
/// 迟早会有一处写错，用户在两个入口看到两个名字。
class DeckPick {
  const DeckPick.subject(int this.deckId) : kind = DeckPickKind.deck;
  const DeckPick.all() : deckId = null, kind = DeckPickKind.all;

  /// 「不属于任何科目」这一类选项（目前只有科目树的「移到顶层」用它）。
  const DeckPick.none() : deckId = null, kind = DeckPickKind.none;

  /// 选中的科目 id；选「全部科目」或「移到顶层」时为 null。
  final int? deckId;

  final DeckPickKind kind;

  bool get isAll => kind == DeckPickKind.all;
  bool get isNone => kind == DeckPickKind.none;
}

/// 返回 null = 用户取消。
///
/// - [allowAll]：第一项给「全部科目」（统计范围用）。
/// - [noneLabel]：给一个「不属于任何科目」的选项，例如科目树的「移到顶层」。
/// - [excludeIds]：不列出的科目（移动时要把自己和自己的子树挡掉）。
Future<DeckPick?> showDeckTreePicker(
  BuildContext context, {
  required DeckTree tree,
  int? selectedId,
  bool allowAll = false,
  String? noneLabel,
  Set<int> excludeIds = const {},
  String title = '选择科目',
  String searchHint = '搜索科目',
}) {
  return showModalBottomSheet<DeckPick>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _DeckTreeSheet(
      tree: tree,
      selectedId: selectedId,
      allowAll: allowAll,
      noneLabel: noneLabel,
      excludeIds: excludeIds,
      title: title,
      searchHint: searchHint,
    ),
  );
}

class _DeckTreeSheet extends StatefulWidget {
  const _DeckTreeSheet({
    required this.tree,
    required this.selectedId,
    required this.allowAll,
    required this.noneLabel,
    required this.excludeIds,
    required this.title,
    required this.searchHint,
  });

  final DeckTree tree;
  final int? selectedId;
  final bool allowAll;
  final String? noneLabel;
  final Set<int> excludeIds;
  final String title;
  final String searchHint;

  @override
  State<_DeckTreeSheet> createState() => _DeckTreeSheetState();
}

class _DeckTreeSheetState extends State<_DeckTreeSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final query = _query.trim();
    // 搜索时子级拍平匹配，父命中则连它的子一起留——否则「搜『语法』」
    // 只能找到名字里有「语法」的那科，看不出它属于谁。
    final roots = <Deck>[];
    for (final root in widget.tree.roots) {
      if (widget.excludeIds.contains(root.id)) continue;
      final kids = widget.tree
          .childrenOf(root.id)
          .where((c) => !widget.excludeIds.contains(c.id))
          .toList();
      final keepsRoot = query.isEmpty || root.name.contains(query);
      final keptKids = query.isEmpty
          ? kids
          : kids.where((c) => c.name.contains(query)).toList();
      if (keepsRoot || keptKids.isNotEmpty) roots.add(root);
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.allowAll)
                    TextButton(
                      onPressed: () =>
                          Navigator.pop(context, const DeckPick.all()),
                      child: Text(
                        '全部科目',
                        style: TextStyle(
                          fontSize: 13,
                          color: widget.selectedId == null
                              ? t.colors.accentStrong
                              : t.colors.hint,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: NativeTextField(
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                children: [
                  if (widget.noneLabel != null)
                    _plainRow(
                      t,
                      label: widget.noneLabel!,
                      onTap: () =>
                          Navigator.pop(context, const DeckPick.none()),
                    ),
                  for (final root in roots) ...[
                    _row(
                      t,
                      root,
                      // 父项显示「X（全部）」：选父就是连子科目一起的范围。
                      label: '${root.name}（全部）',
                      onTap: () =>
                          Navigator.pop(context, DeckPick.subject(root.id)),
                      selected: widget.selectedId == root.id,
                    ),
                    for (final child in widget.tree.childrenOf(root.id))
                      if (!widget.excludeIds.contains(child.id) &&
                          (query.isEmpty ||
                              child.name.contains(query) ||
                              root.name.contains(query)))
                        _row(
                          t,
                          child,
                          label: '${root.name} › ${child.name}',
                          onTap: () =>
                              Navigator.pop(context, DeckPick.subject(child.id)),
                          selected: widget.selectedId == child.id,
                        ),
                  ],
                  if (roots.isEmpty && widget.noneLabel == null)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        query.isEmpty ? '还没有科目' : '没有匹配的科目',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: t.colors.hint),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plainRow(
    PaperTheme t, {
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(t.radii.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(label, style: const TextStyle(fontSize: 14)),
      ),
    );
  }

  Widget _row(
    PaperTheme t,
    Deck deck, {
    required String label,
    required VoidCallback onTap,
    required bool selected,
  }) {
    final isChild = deck.parentId != null;
    return InkWell(
      borderRadius: BorderRadius.circular(t.radii.sm),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(isChild ? 34 : 16, 10, 16, 10),
        child: Row(
          children: [
            if (isChild)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(
                  Icons.subdirectory_arrow_right,
                  size: 14,
                  color: t.colors.hint,
                ),
              ),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isChild ? 13 : 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? t.colors.accentStrong : null,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check, size: 18, color: t.colors.accentStrong),
          ],
        ),
      ),
    );
  }
}
