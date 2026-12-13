import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_shell.dart';
import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_repository.dart';

/// /ai：AI 首页（契约 §3.5）。
///
/// 状态条 → 四宫格 → 最近会话（最多 5 条）→ 草稿箱入口 → 隐私页脚。
class AiPage extends ConsumerStatefulWidget {
  const AiPage({super.key});

  @override
  ConsumerState<AiPage> createState() => _AiPageState();
}

class _AiPageState extends ConsumerState<AiPage> {
  Future<List<AiSession>>? _sessions;
  Future<List<AiDraft>>? _drafts;
  bool _kicked = false;

  void _reload() {
    final repo = ref.read(aiRepositoryProvider);
    setState(() {
      _sessions = repo.listSessions(limit: 5);
      _drafts = repo.listDrafts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    if (!_kicked) {
      _kicked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    }
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: ContentWidth(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 10, 20, navContentBottomInset(context)),
                children: [
                  Text('AI', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 2),
                  Text(
                    '默认离线；云端 AI 是自选功能',
                    style: TextStyle(fontSize: 13, color: t.colors.hint),
                  ),
                  const SizedBox(height: 14),
                  _statusBar(t),
                  const SizedBox(height: 14),
                  _capabilityGrid(t),
                  const SizedBox(height: 18),
                  _recentSessions(t),
                  const SizedBox(height: 12),
                  _draftEntry(t),
                  const SizedBox(height: 18),
                  _privacyFooter(t),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 状态条：本地检索的真实索引状态 + 云端是否已配置。
  ///
  /// 这里如实说「还有几张开量没算」：补齐在后台跑，用户该看得见进度，
  /// 而不是被一句永不变的「已就绪」糊弄。
  Widget _statusBar(PaperTheme t) {
    return FutureBuilder<bool>(
      future: ref.read(aiSecretStoreProvider).hasApiKey(),
      builder: (context, snapshot) {
        final hasKey = snapshot.data ?? false;
        return PaperCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          onTap: () => context.go('/settings'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FutureBuilder<int>(
                future: ref.read(embeddingIndexerProvider).pendingCount(),
                builder: (context, snap) {
                  final pending = snap.data;
                  final String detail;
                  if (pending == null) {
                    detail = '语义检索 · 索引状态未知';
                  } else if (pending == 0) {
                    detail = '已就绪 · 语义向量（bge-small-zh int8）';
                  } else {
                    detail = '语义向量 · 还有 $pending 张待索引（后台补齐）';
                  }
                  return _statusRow(
                    t,
                    Icons.memory,
                    '本地检索',
                    detail,
                    ok: pending == 0,
                  );
                },
              ),
              const SizedBox(height: 8),
              _statusRow(
                t,
                Icons.cloud_outlined,
                '云端 AI',
                hasKey ? '已保存密钥，去设置里开启' : '未配置 · 点这里去设置',
                ok: hasKey,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _statusRow(
    PaperTheme t,
    IconData icon,
    String title,
    String detail, {
    required bool ok,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: ok ? t.colors.success : t.colors.text3),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.colors.text2,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ),
      ],
    );
  }

  /// 四宫格（契约 §3.5）：解释这张卡 / 生成相似卡 / 从文本生成卡 / 查缺补漏。
  Widget _capabilityGrid(PaperTheme t) {
    final items = <(IconData, String, String)>[
      (Icons.menu_book_outlined, '解释这张卡', '把当前卡片讲清楚'),
      (Icons.copy_all_outlined, '生成相似卡', '同知识点的变体'),
      (Icons.note_add_outlined, '从文本生成卡', '粘贴一段笔记'),
      (Icons.troubleshoot_outlined, '查缺补漏', '今天该重点看什么'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth < 520;
        final cellWidth = twoCol
            ? (constraints.maxWidth - 10) / 2
            : (constraints.maxWidth - 30) / 4;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in items)
              SizedBox(
                width: cellWidth,
                child: _capabilityCard(
                  t,
                  item.$1,
                  item.$2,
                  item.$3,
                  onTap: () => _openCapability(item.$2),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _capabilityCard(
    PaperTheme t,
    IconData icon,
    String title,
    String hint, {
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radii.md),
        onTap: onTap ?? () => _startSession(kindHint: title),
        child: Ink(
          decoration: BoxDecoration(
            color: t.colors.surface,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: t.colors.cardLine),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: t.colors.accentStrong),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.colors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(hint, style: TextStyle(fontSize: 11, color: t.colors.hint)),
            ],
          ),
        ),
      ),
    );
  }

  /// 四宫格各自落到自己的入口（不再一律开空会话）。
  void _openCapability(String title) {
    switch (title) {
      case '从文本生成卡':
        // 这一格要真的能粘东西，以前点开是个空会话。
        context.push('/ai/from-text');
      default:
        _startSession(kindHint: title);
    }
  }

  Future<void> _startSession({String? kindHint}) async {
    final repo = ref.read(aiRepositoryProvider);
    final session = await repo.createSession(title: kindHint ?? '新会话');
    if (!mounted) return;
    context.push('/ai/session/${session.id}');
    _reload();
  }

  Widget _recentSessions(PaperTheme t) {
    return FutureBuilder<List<AiSession>>(
      future: _sessions,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const <AiSession>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '最近会话',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.colors.text2,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.push('/ai/sessions'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('全部 ›', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (sessions.isEmpty)
              PaperCard(
                child: Text(
                  '还没有会话。点上面任意一个能力开始。',
                  style: TextStyle(fontSize: 12, color: t.colors.hint),
                ),
              )
            else
              for (final s in sessions) ...[
                _sessionTile(t, s),
                const SizedBox(height: 8),
              ],
          ],
        );
      },
    );
  }

  Widget _sessionTile(PaperTheme t, AiSession session) {
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap: () => context.push('/ai/session/${session.id}'),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: t.colors.accentSoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              session.kind.label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: t.colors.accentStrong,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              session.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: t.colors.text),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _relativeTime(session.updatedAt),
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ],
      ),
    );
  }

  String _relativeTime(DateTime at) {
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 30) return '${diff.inDays} 天前';
    return '${at.month}月${at.day}日';
  }

  Widget _draftEntry(PaperTheme t) {
    return FutureBuilder<List<AiDraft>>(
      future: _drafts,
      builder: (context, snapshot) {
        final count = (snapshot.data ?? const <AiDraft>[]).length;
        return PaperCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          onTap: () => context.push('/ai/drafts'),
          child: Row(
            children: [
              Icon(Icons.inbox_outlined, size: 18, color: t.colors.text3),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  count == 0 ? '草稿箱是空的' : '待审草稿 $count 张',
                  style: TextStyle(fontSize: 13, color: t.colors.text2),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: t.colors.text3),
            ],
          ),
        );
      },
    );
  }

  Widget _privacyFooter(PaperTheme t) {
    return Center(
      child: Text(
        'AI 只产出草稿，入库前由你确认。发送的卡片与笔记文本会传到所选模型服务。',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
      ),
    );
  }
}
