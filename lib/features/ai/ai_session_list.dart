import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_repository.dart';

/// 会话列表的**唯一实现**（契约 §3.6 / §7.12）。
///
/// 同一份列表出现在三处，行为必须一致，所以只有这一个：
///   1. 会话页 ≥1024dp 时左侧常驻（280dp；641–1023 收窄到 200dp）
///   2. 常驻关闭、或窄屏时，点标题旁的列表按钮 → 底部抽屉
///   3. /ai/sessions 整页列表也复用同一个条目
///
/// 条目：标题 + 类型徽标、右滑删除、点开进会话。
class AiSessionListTile extends StatelessWidget {
  const AiSessionListTile({
    super.key,
    required this.session,
    required this.onTap,
    this.onDelete,
    this.selected = false,
    this.dense = false,
  });

  final AiSession session;
  final VoidCallback onTap;
  final Future<void> Function()? onDelete;
  final bool selected;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final card = PaperCard(
      padding: EdgeInsets.fromLTRB(12, dense ? 8 : 10, 10, dense ? 8 : 10),
      color: selected ? t.colors.accentSoft : null,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: dense ? 12 : 13,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: t.colors.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        session.kind.label,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: t.colors.accentStrong,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _relativeTime(session.updatedAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: t.colors.hint),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final remove = onDelete;
    if (remove == null) return card;
    return Dismissible(
      key: ValueKey('ai-session-${session.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: t.colors.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(t.radii.lg),
        ),
        child: Icon(Icons.delete_outline, size: 18, color: t.colors.danger),
      ),
      // 契约 §2.3（唯一真相源）：左滑**弹确认框**，不直接删。
      // 刻意与 v2 卡库的「左滑露出删除按钮」不同——落地时不要对齐成按钮。
      confirmDismiss: (_) async {
        final t = PaperTheme.of(context);
        final ok = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('删除这个会话？'),
            content: Text(
              '消息会一起移出列表。这是软删除，数据仍在本机，'
              '可用「彻底清除」物理移除。',
              style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text2),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: FilledButton.styleFrom(
                  backgroundColor: t.colors.danger,
                  foregroundColor: t.colors.onAccent,
                ),
                child: const Text('删除'),
              ),
            ],
          ),
        );
        return ok ?? false;
      },
      onDismissed: (_) => remove(),
      child: card,
    );
  }

  static String _relativeTime(DateTime at) {
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 30) return '${diff.inDays} 天前';
    return '${at.month}月${at.day}日';
  }
}

/// 会话列表面板：常驻列与抽屉共用（同一份数据、同一套交互）。
class AiSessionListPanel extends ConsumerStatefulWidget {
  const AiSessionListPanel({
    super.key,
    required this.onOpen,
    this.activeSessionId,
    this.onClose,
    this.dense = false,
    this.showNewSession = true,
  });

  /// 打开某条会话。常驻列传「push」，抽屉传「先关抽屉再 push」。
  final void Function(AiSession session) onOpen;

  /// 当前正在看的会话（高亮）。
  final int? activeSessionId;

  final VoidCallback? onClose;

  /// 收窄档（641–1023 常驻列 200dp）用更紧凑的条目。
  final bool dense;

  final bool showNewSession;

  @override
  ConsumerState<AiSessionListPanel> createState() => _AiSessionListPanelState();
}

class _AiSessionListPanelState extends ConsumerState<AiSessionListPanel> {
  List<AiSession>? _sessions;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final sessions = await ref
          .read(aiRepositoryProvider)
          .listSessions(limit: 100);
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  Future<void> _delete(AiSession session) async {
    await ref.read(aiRepositoryProvider).deleteSession(session.id);
    await _reload();
  }

  Future<void> _create() async {
    final session = await ref
        .read(aiRepositoryProvider)
        .createSession(title: '新会话');
    if (!mounted) return;
    await _reload();
    widget.onOpen(session);
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final sessions = _sessions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '会话',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text2,
                  ),
                ),
              ),
              if (widget.showNewSession)
                IconButton(
                  tooltip: '新会话',
                  visualDensity: VisualDensity.compact,
                  onPressed: _create,
                  icon: const Icon(Icons.add_comment_outlined, size: 18),
                  color: t.colors.text2,
                ),
              if (widget.onClose != null)
                IconButton(
                  tooltip: '关闭',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close, size: 18),
                  color: t.colors.text2,
                ),
            ],
          ),
        ),
        Expanded(
          // 加载态用**静态**骨架：这里是常驻列，放无限动画会让
          // pumpAndSettle 永不收敛，也会在真机上一直抖。
          child: sessions == null
              ? const _SessionListSkeleton()
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '会话列表读取失败',
                      style: TextStyle(fontSize: 11, color: t.colors.danger),
                    ),
                  ),
                )
              : sessions.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '还没有会话',
                      style: TextStyle(fontSize: 11, color: t.colors.hint),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  itemCount: sessions.length,
                  separatorBuilder: (context, i) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final s = sessions[i];
                    return AiSessionListTile(
                      session: s,
                      dense: widget.dense,
                      selected: s.id == widget.activeSessionId,
                      onTap: () => widget.onOpen(s),
                      onDelete: () => _delete(s),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// 常驻列的静态加载骨架（不做动画，避免 pumpAndSettle 不收敛）。
class _SessionListSkeleton extends StatelessWidget {
  const _SessionListSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: t.colors.surface,
                borderRadius: BorderRadius.circular(t.radii.md),
                border: Border.all(color: t.colors.cardLine),
              ),
            ),
          ),
      ],
    );
  }
}

/// 进会话的统一入口（写死在列表里会被测试/多入口改成不一致的路径）。
void openAiSession(BuildContext context, AiSession session) {
  context.push('/ai/session/${session.id}');
}

/// 底部抽屉：常驻关闭后任何宽度都用它；窄屏也用。
///
/// 真实交互：遮罩（barrier）、关闭按钮、点会话后自动关闭；
/// 桌面/键盘的 Esc 由 [CallbackShortcuts] 在抽屉内部兜住（契约 §3.6）。
Future<void> showAiSessionsSheet(BuildContext context, {int? activeSessionId}) {
  final t = PaperTheme.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.colors.surface,
    builder: (sheetContext) {
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(sheetContext).pop(),
        },
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.68,
            child: AiSessionListPanel(
              activeSessionId: activeSessionId,
              onClose: () => Navigator.of(sheetContext).pop(),
              onOpen: (session) {
                Navigator.of(sheetContext).pop();
                if (context.mounted) openAiSession(context, session);
              },
            ),
          ),
        ),
      );
    },
  ).whenComplete(() {});
}

/// 「把这条记下来吗？」（契约 §3.6 记忆定位）：内嵌卡片形式的确认提示。
///
/// **不写库**，返回用户是否同意；由调用方决定记成会话记忆还是全局记忆。
Future<bool> showRememberMemoryDialog(
  BuildContext context, {
  required String content,
}) async {
  final t = PaperTheme.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('把这条记下来吗？'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            content.length > 120 ? '${content.substring(0, 120)}…' : content,
            style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text),
          ),
          const SizedBox(height: 10),
          Text(
            '记下来后，以后的提问会自动带上这条（不会覆盖卡片与笔记）。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('不用'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('记下来'),
        ),
      ],
    ),
  );
  return result == true;
}
