part of 'library_page.dart';

enum _CardAction { addTag, buryTomorrow, askAi, delete, move }

/// 卡库顶栏：标题独占一行，6 个操作单独一行（手机 3×2 的排布由 Wrap 自然换行）。
class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.deckName,
    required this.mode,
    required this.onToggleMode,
    required this.actions,
    required this.starredOnly,
    required this.onToggleStarredOnly,
  });

  final String deckName;
  final _ViewMode mode;
  final VoidCallback onToggleMode;
  final List<Widget> actions;

  /// 当前是否「只看收藏」。
  final bool starredOnly;

  /// 切换「只看收藏」。
  final VoidCallback onToggleStarredOnly;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // v3.8 用户口径：「卡库」文字右边、整行右对齐放一颗星星，
          // 点它只看收藏的卡片，再点回全部。
          // 星星跟标题同一行（不在图标条里），因为它筛的是「内容」不是「工具」。
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                AppStrings.libraryTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Spacer(),
              _StarFilterButton(
                active: starredOnly,
                onTap: onToggleStarredOnly,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            deckName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: t.colors.hint),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 2,
            runSpacing: 2,
            children: [
              ...actions,
              IconButton(
                tooltip: mode == _ViewMode.list ? '切换为网格' : '切换为列表',
                onPressed: onToggleMode,
                icon: Icon(
                  mode == _ViewMode.list
                      ? Icons.grid_view_outlined
                      : Icons.view_list_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({required this.action, required this.onTap});

  final _LibraryAction action;
  final void Function(_LibraryAction) onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: action.label,
      onPressed: () => onTap(action),
      icon: Icon(action.icon),
    );
  }
}

/// 「只看收藏」的星星按钮（v3.8 契约 §2.16）。
///
/// 与图标条里的那排工具区分开：它是**筛选状态**，所以选中时实心 + 浅底，
/// 未选中时只有一个描边星星。点击区 40×40，比纯 24dp 图标好点。
class _StarFilterButton extends StatelessWidget {
  const _StarFilterButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Semantics(
      button: true,
      toggled: active,
      label: active ? '显示全部卡片' : '只看收藏的卡片',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: active ? t.colors.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  active ? Icons.star : Icons.star_border,
                  size: 20,
                  color: active ? t.colors.accentStrong : t.colors.text3,
                ),
                const SizedBox(width: 4),
                Text(
                  active ? '收藏中' : '只看收藏',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active ? t.colors.accentStrong : t.colors.hint,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.onClose,
    required this.onSelectAll,
    required this.onAskAi,
  });

  final int count;
  final VoidCallback onClose;
  final VoidCallback onSelectAll;

  /// 把选中的卡带进 AI 会话（契约 §2.4 AI 区）。
  final VoidCallback onAskAi;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        color: t.colors.accentSoft,
        border: Border(bottom: BorderSide(color: t.colors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '退出多选',
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 20),
          ),
          Expanded(
            child: Text(
              '已选择 $count 张',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: t.colors.accentStrong,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onAskAi,
            icon: const Icon(Icons.auto_awesome_outlined, size: 16),
            label: const Text('问 AI'),
          ),
          TextButton(onPressed: onSelectAll, child: const Text('全选')),
        ],
      ),
    );
  }
}

/// 滑动卡片：左侧（右滑露出）加标签/埋到明天；右侧（左滑露出）删除/移动。
///
/// 契约 §7.8：露出 148，位移 >40 吸附全开，否则回弹。
class _SwipeableCard extends StatefulWidget {
  const _SwipeableCard({
    super.key,
    required this.card,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.onAction,
    required this.trailing,
    required this.store,
  });

  final MediaStore store;
  final CardItem card;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final void Function(_CardAction) onAction;
  final Widget trailing;

  @override
  State<_SwipeableCard> createState() => _SwipeableCardState();
}

class _SwipeableCardState extends State<_SwipeableCard> {
  static const double _reveal = 148;
  static const double _snap = 40;

  double _offset = 0;

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _offset = (_offset + details.delta.dx).clamp(-_reveal, _reveal);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    setState(() {
      if (_offset.abs() > _snap) {
        _offset = _offset > 0 ? _reveal : -_reveal;
      } else {
        _offset = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // 多选模式下不做滑动（避免与点选冲突）。
    if (widget.selectionMode) {
      return _plain();
    }
    // 动作层始终在树里（手势/布局稳定），但完全透明时不绘制。
    // 裁剪只包住卡片本体：间距放在裁剪之外，否则色块会伸进卡片下沿的留白。
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(t.radii.lg),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: _offset == 0,
                  child: Opacity(
                    opacity: _offset == 0 ? 0 : 1,
                    child: Row(
                      children: [
                        // 右滑露出的两个动作在左。
                        _SwipeAction(
                          width: _reveal / 2,
                          color: t.colors.accentSoft,
                          fg: t.colors.accentStrong,
                          icon: Icons.sell_outlined,
                          label: '加标签',
                          onTap: () {
                            widget.onAction(_CardAction.addTag);
                            setState(() => _offset = 0);
                          },
                        ),
                        _SwipeAction(
                          width: _reveal / 2,
                          color: t.colors.surface2,
                          fg: t.colors.text2,
                          icon: Icons.bedtime_outlined,
                          label: '明天',
                          onTap: () {
                            widget.onAction(_CardAction.buryTomorrow);
                            setState(() => _offset = 0);
                          },
                        ),
                        const Spacer(),
                        // 左滑露出：问 AI / 删除 / 移动（三个各 148/3，避免挤压）。
                        _SwipeAction(
                          width: _reveal / 3,
                          color: t.colors.surface2,
                          fg: t.colors.accentStrong,
                          icon: Icons.auto_awesome_outlined,
                          label: '问AI',
                          onTap: () {
                            widget.onAction(_CardAction.askAi);
                            setState(() => _offset = 0);
                          },
                        ),
                        _SwipeAction(
                          width: _reveal / 3,
                          color: t.colors.danger.withValues(alpha: 0.12),
                          fg: t.colors.danger,
                          icon: Icons.delete_outline,
                          label: '删除',
                          onTap: () {
                            widget.onAction(_CardAction.delete);
                            setState(() => _offset = 0);
                          },
                        ),
                        _SwipeAction(
                          width: _reveal / 3,
                          color: t.colors.surface2,
                          fg: t.colors.text2,
                          icon: Icons.drive_file_move_outlined,
                          label: '移动',
                          onTap: () {
                            widget.onAction(_CardAction.move);
                            setState(() => _offset = 0);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(_offset, 0),
                child: GestureDetector(
                  onHorizontalDragUpdate: _onDragUpdate,
                  onHorizontalDragEnd: _onDragEnd,
                  child: _tile(),
                ),
              ),
            ],
          ),
        ),
        widget.trailing,
      ],
    );
  }

  Widget _tile() {
    return _CardTile(
      card: widget.card,
      selected: widget.selected,
      selectionMode: widget.selectionMode,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      store: widget.store,
    );
  }

  /// 无滑动（多选模式）时：卡片 + 间距。多选下也不漏色块，所以不需要裁剪层。
  Widget _plain() {
    return Column(children: [_tile(), widget.trailing]);
  }
}

/// 「加标签」对话框：自己持有 TextEditingController，随 State 一起销毁。
class _TagDialog extends StatefulWidget {
  const _TagDialog();

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _controller.text.trim();
    Navigator.pop(context, v.isEmpty ? null : v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('加标签'),
      content: NativeTextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(hintText: '标签名'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(onPressed: _submit, child: const Text(AppStrings.confirm)),
      ],
    );
  }
}

class _SwipeAction extends StatelessWidget {
  const _SwipeAction({
    required this.width,
    required this.color,
    required this.fg,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final double width;
  final Color color;
  final Color fg;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            color: color,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: fg),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(fontSize: 11, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.card,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.store,
  });

  final MediaStore store;
  final CardItem card;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return GestureDetector(
      onLongPress: onLongPress,
      child: PaperCard(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        color: selected ? t.colors.accentSoft : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (selectionMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      size: 18,
                      color: selected ? t.colors.accentStrong : t.colors.text3,
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: card.state.isNew
                        ? t.colors.accentSoft
                        : t.colors.surface2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    card.state.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: card.state.isNew
                          ? t.colors.accentStrong
                          : t.colors.text3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  relativeDayLabel(card.due, DateTime.now()),
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
                const Spacer(),
                if (card.tags.isNotEmpty)
                  Text(
                    card.tags.take(2).join(' · '),
                    style: TextStyle(fontSize: 11, color: t.colors.hint),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // 契约 §2.10：列表只显示第一个文本字段；有图时右侧 44×44 缩略图。
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.front,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.back,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.6,
                          color: t.colors.text3,
                        ),
                      ),
                    ],
                  ),
                ),
                if (card.firstImageValue != null) ...[
                  const SizedBox(width: 10),
                  MediaImage(
                    value: card.firstImageValue!,
                    store: store,
                    semanticsLabel: '封面图',
                    thumbnail: true,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GridTile extends StatelessWidget {
  const _GridTile({
    required this.card,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.store,
  });

  final MediaStore store;
  final CardItem card;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return GestureDetector(
      onLongPress: onLongPress,
      child: PaperCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        color: selected ? t.colors.accentSoft : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (selectionMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      size: 16,
                      color: selected ? t.colors.accentStrong : t.colors.text3,
                    ),
                  ),
                Expanded(
                  child: Text(
                    card.state.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: card.state.isNew
                          ? t.colors.accentStrong
                          : t.colors.text3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Text(
                card.front,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              relativeDayLabel(card.due, DateTime.now()),
              style: TextStyle(fontSize: 10, color: t.colors.hint),
            ),
          ],
        ),
      ),
    );
  }
}
