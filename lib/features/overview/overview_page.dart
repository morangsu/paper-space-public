import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_shell.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../ai/ai_suggestion.dart';
import '../review/mix_entry.dart';
import '../decks/deck_picker.dart';
import '../settings/settings_repository.dart';
import '../decks/models.dart';
import '../stats/stats_repository.dart';
import '../sync/sync_settings.dart';

/// 总览页里的并排/堆叠断点（契约 §3.1：7 天柱与热力 <640 上下堆叠）。
const double kOverviewStackBreakpoint = 640;

/// /overview：v2 的启动默认页（契约 §3.1，8 块）。
///
/// 块序：①顶栏 ②今日进度卡 ③主行动 ④待办四格 ⑤7 天柱 + 近 30 天热力
/// ⑥AI 建议占位 ⑦快捷入口。
/// 进度卡讲「完成」，待办四格讲「剩余」，同一数字不出现两次（契约 §7.18）。
class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});

  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
  Future<StatsSnapshot>? _future;
  Future<SyncSettings>? _syncFuture;
  bool _kicked = false;

  @override
  void initState() {
    super.initState();
    _syncFuture = ref.read(syncSettingsRepositoryProvider).load();
  }

  void _reload() {
    final deck = ref.read(currentDeckProvider);
    setState(() {
      _future = ref
          .read(statsRepositoryProvider)
          .load(
            deckId: deck?.id,
            // v3.3：总览的今日进度同样按当前节点（含子科目）算。
            scopeIds: deck == null ? null : ref.read(cardScopeIdsProvider),
            now: DateTime.now(),
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final decksAsync = ref.watch(decksProvider);
    if (!decksAsync.isLoading && !_kicked) {
      _kicked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    }
    ref.listen(dataRevisionProvider, (_, _) {
      if (_future != null) _reload();
    });

    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: ContentWidth(
              child: FutureBuilder<StatsSnapshot>(
                future: _future,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _content(context, t, deck, snapshot.data!, settings);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(
    BuildContext context,
    PaperTheme t,
    Deck? deck,
    StatsSnapshot data,
    AppSettings settings,
  ) {
    final dueToday = data.dueNext7.isEmpty ? 0 : data.dueNext7.first.count;
    return ListView(
      // 底部留白按「手势条 + 悬浮底栏」实算，不再写死 150。
      padding: EdgeInsets.fromLTRB(20, 10, 20, navContentBottomInset(context)),
      children: [
        _TopBar(
          deck: deck,
          syncFuture: _syncFuture,
          onPickDeck: () => _switchSubject(deck),
        ),
        const SizedBox(height: 14),
        _progressCard(context, t, data),
        const SizedBox(height: 12),
        _mainAction(context, t, dueToday),
        const SizedBox(height: 12),
        _todoGrid(context, t, data, dueToday),
        if (data.total > 0 && _backupOverdue(settings.lastBackupAt)) ...[
          const SizedBox(height: 12),
          _backupReminder(context, t, settings.lastBackupAt),
        ],
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final bars = _DueBars(
              days: data.dueNext7,
              onTap: () => _openFromOverview(context, '/stats'),
            );
            final heat = _Heatmap(
              days: data.heatDays,
              onTap: () => _openFromOverview(context, '/stats'),
            );
            if (constraints.maxWidth < kOverviewStackBreakpoint) {
              return Column(children: [bars, const SizedBox(height: 12), heat]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: bars),
                const SizedBox(width: 12),
                Expanded(flex: 6, child: heat),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _aiSuggestion(context, t, data, dueToday, deck),
        const SizedBox(height: 12),
        _quickLinks(context, t),
      ],
    );
  }

  bool _backupOverdue(int? lastBackupAt) {
    if (lastBackupAt == null) return true;
    final age = DateTime.now().millisecondsSinceEpoch - lastBackupAt;
    return age > const Duration(days: 14).inMilliseconds;
  }

  String _formatBackupTime(int milliseconds) {
    final d = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _backupReminder(
    BuildContext context,
    PaperTheme t,
    int? lastBackupAt,
  ) {
    final title = lastBackupAt == null ? '还没有导出过数据备份' : '距离上次备份已超过 14 天';
    final detail = lastBackupAt == null
        ? '卸载应用、换机或数据库损坏前，建议先导出 .paperbak 备份包。'
        : '上次导出：${_formatBackupTime(lastBackupAt)}。建议每 14 天导出一次。';
    return PaperCard(
      key: const ValueKey('overview-backup-reminder'),
      color: t.colors.warning.withValues(alpha: 0.08),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Icon(Icons.backup_outlined, size: 20, color: t.colors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: t.colors.text2,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            key: const ValueKey('overview-backup-action'),
            onPressed: () => _openFromOverview(context, '/settings/data'),
            child: const Text('去备份'),
          ),
        ],
      ),
    );
  }

  Widget _progressCard(BuildContext context, PaperTheme t, StatsSnapshot data) {
    final today = data.days.isEmpty ? null : data.days.last;
    final total = today?.total ?? 0;
    final accuracy = total == 0 ? null : (1 - today!.again / total);
    final done = data.todayReview;
    final limit = data.reviewLimit;
    final ratio = (limit == null || limit <= 0)
        ? 0.0
        : (done / limit).clamp(0.0, 1.0);
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '今日进度',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _openFromOverview(context, '/stats'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                // 视觉上保留「统计 ›」，但朗读时不念箭头符号。
                child: const Text(
                  '统计 ›',
                  style: TextStyle(fontSize: 12),
                  semanticsLabel: '查看统计',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: StatBlock(
                  value: limit == null ? '$done' : '$done/$limit',
                  label: '复习',
                  color: t.colors.accentStrong,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: data.newLimit == null
                      ? '${data.todayNew}'
                      : '${data.todayNew}/${data.newLimit}',
                  label: '新卡',
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: accuracy == null
                      ? '—'
                      : '${(accuracy * 100).round()}%',
                  label: '正确率',
                  color: t.colors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: t.colors.progress,
              valueColor: AlwaysStoppedAnimation(t.colors.accent),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              data.streak == 0 ? '今天还没开始' : '连续 ${data.streak} 天',
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mainAction(BuildContext context, PaperTheme t, int dueToday) {
    if (dueToday <= 0) {
      return PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('今天没有到期卡片', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '新建几张，或者导入一个卡片包。',
              style: TextStyle(fontSize: 13, color: t.colors.hint),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => context.push('/editor'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 40),
                  ),
                  child: const Text(AppStrings.newCard),
                ),
                OutlinedButton(
                  onPressed: () => context.push('/import'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 40),
                  ),
                  child: const Text(AppStrings.importAction),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openFromOverview(context, '/practice'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 40),
                  ),
                  icon: const Icon(Icons.quiz_outlined, size: 16),
                  label: const Text('去刷题'),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: () => context.go('/review'),
            child: Text(
              '开始复习（$dueToday）',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        // v3.0.1 契约 §2.2：主行动旁加次要按钮，≥2 个科目有到期卡才出现。
        const MixEntry(),
      ],
    );
  }

  Widget _todoGrid(
    BuildContext context,
    PaperTheme t,
    StatsSnapshot data,
    int dueToday,
  ) {
    final cells = <Widget>[
      _TodoCell(label: '今天到期', value: dueToday, color: t.colors.accentStrong),
      _TodoCell(
        label: '新卡',
        value: data.newCards,
        color: t.colors.accentStrong,
      ),
      _TodoCell(label: '学习中', value: data.learning, color: t.colors.warning),
      _TodoCell(label: '重学', value: data.relearning, color: t.colors.danger),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // 契约 §3.1：待办四格一排。只有极窄屏（<300，例如 320dp 手机去掉留白）
        // 才折成 2×2，360dp 主流手机保持一排四格。
        final perRow = constraints.maxWidth < 300 ? 2 : 4;
        final rows = <Widget>[];
        for (var i = 0; i < cells.length; i += perRow) {
          final end = i + perRow > cells.length ? cells.length : i + perRow;
          final slice = cells.sublist(i, end);
          if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
          rows.add(
            Row(
              children: [
                for (var j = 0; j < slice.length; j++) ...[
                  if (j > 0) const SizedBox(width: 8),
                  Expanded(child: slice[j]),
                ],
                // 不满一行时补空位，保持格子等宽。
                for (var j = slice.length; j < perRow; j++) ...[
                  const SizedBox(width: 8),
                  const Expanded(child: SizedBox()),
                ],
              ],
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }

  /// ⑥ AI 建议：按本地统计规则给出今天最该做的一件事。
  ///
  /// 不进网络：总览页每次进入都要出结果，走云端既慢又花钱。
  /// 想做「问 AI」时，按钮把当前科目带进 AI 会话，由模型做更细的分析。
  Widget _aiSuggestion(
    BuildContext context,
    PaperTheme t,
    StatsSnapshot data,
    int dueToday,
    Deck? deck,
  ) {
    final suggestion = buildAiSuggestion(
      data: data,
      dueToday: dueToday,
      deck: deck,
    );
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      color: t.colors.accentSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 18,
                color: t.colors.accentStrong,
              ),
              const SizedBox(width: 8),
              // 这块**不是 AI 生成的**：它是本地统计规则算出来的确定性提示。
              // 叫「AI 建议」会让用户以为背后有模型，实际每次进页面都走同一套规则，
              // 也不联网。改成「今日提示」才名副其实。
              Text(
                '今日提示',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: t.colors.accentStrong,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            suggestion.headline,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: t.colors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            suggestion.detail,
            style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.text2),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (suggestion.actionLabel != null)
                FilledButton(
                  onPressed: () => _openFromOverview(
                    context,
                    suggestion.actionLocation ?? '/review',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(suggestion.actionLabel!),
                ),
              const Spacer(),
              // 本地规则只能给出「该做什么」，说不出「为什么是这个」。
              // 这个入口把这句提示 + 当前科目一起带进 AI 会话，让模型做更细的判断。
              // 注意：AI **不能**改 FSRS 参数或到期日，只能给建议、由用户自己决定。
              TextButton.icon(
                onPressed: () => _askAiAboutToday(deck, suggestion),
                icon: const Icon(Icons.chat_bubble_outline, size: 14),
                label: const Text('问 AI 讨细节', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 把「今天该重点看什么」带进 AI 会话（不强制带卡，让模型按科目上下文答）。
  ///
  /// 提示词从 PromptStore 读：用户可在设置里改，改过就用改过的。
  Future<void> _askAiAboutToday(Deck? deck, AiSuggestion suggestion) async {
    final repo = ref.read(aiRepositoryProvider);
    final session = await repo.createSession(title: '今天该重点看什么');
    if (!mounted) return;
    final prompt = await ref.read(promptStoreProvider).load('todayPlan');
    if (!mounted) return;
    // 把这条本地提示一并带进对话：模型不用猜「今天怎么了」，
    // 直接在已知结论上往下展开。AI 只出建议，不动 FSRS。
    final context2 = '今天的本地提示是：${suggestion.headline}。${suggestion.detail}';
    final ask = Uri.encodeComponent('$prompt\n\n$context2');
    context.push('/ai/session/${session.id}?ask=$ask');
  }

  Widget _quickLinks(BuildContext context, PaperTheme t) {
    final items = <(IconData, String, String)>[
      (Icons.add_circle_outline, AppStrings.newCard, '/editor'),
      // v3.4 契约 §2.5：总览快捷入口在「新建卡片」旁加「扫描」。
      (Icons.document_scanner_outlined, '扫描', '/scan'),
      (Icons.file_upload_outlined, AppStrings.importAction, '/import'),
      (Icons.quiz_outlined, '刷题', '/practice'),
      (Icons.sync_outlined, '同步', '/sync'),
      (Icons.insights_outlined, AppStrings.statsTitle, '/stats'),
    ];
    return _buildQuickLinks(context, t, items);
  }

  static const _shellBranchPaths = <String>{
    '/overview',
    '/review',
    '/library',
    '/ai',
    '/settings',
  };

  /// 总览在壳内：壳外页面（/stats、/sync 等）必须 push 才能系统返回；
  /// 用 go 会把整棵导航栈替换成单页，手机按返回键直接退出应用。
  void _openFromOverview(BuildContext context, String location) {
    final path = Uri.tryParse(location)?.path ?? location;
    if (_shellBranchPaths.contains(path)) {
      context.go(location);
    } else {
      context.push(location);
    }
  }

  Widget _buildQuickLinks(
    BuildContext context,
    PaperTheme t,
    List<(IconData, String, String)> items,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 420 ? 3 : items.length;
        final itemWidth = (constraints.maxWidth - (columns - 1) * 8) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: itemWidth,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(t.radii.md),
                    onTap: () => _openFromOverview(context, items[i].$3),
                    child: Ink(
                      decoration: BoxDecoration(
                        color: t.colors.surface,
                        borderRadius: BorderRadius.circular(t.radii.md),
                        border: Border.all(color: t.colors.cardLine),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          Icon(
                            items[i].$1,
                            size: 18,
                            color: t.colors.accentStrong,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            items[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: t.colors.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _switchSubject(Deck? current) async {
    final tree = ref.read(deckTreeProvider);
    if (tree.decks.isEmpty) return;
    // v3.3：树形弹层，父项「X（全部）」= 含子科目。
    final picked = await showDeckTreePicker(
      context,
      tree: tree,
      selectedId: current?.id,
      title: AppStrings.switchSubject,
    );
    if (picked == null || picked.deckId == null) return;
    await ref.read(settingsProvider.notifier).selectDeck(picked.deckId!);
    if (!mounted) return;
    _reload();
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.deck,
    required this.syncFuture,
    required this.onPickDeck,
  });

  final Deck? deck;
  final Future<SyncSettings>? syncFuture;
  final VoidCallback onPickDeck;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final now = DateTime.now();
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PaperPill(
          label: deck?.name ?? '未选择科目',
          icon: Icons.menu_book_outlined,
          selected: true,
          trailingArrow: true,
          onTap: onPickDeck,
        ),
        Text(
          '今天 · ${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}',
          style: TextStyle(fontSize: 12, color: t.colors.hint),
        ),
        FutureBuilder<SyncSettings>(
          future: syncFuture,
          builder: (context, snapshot) {
            final s = snapshot.data;
            final label = (s != null && s.hasWebDav)
                ? '已配置同步'
                : (s?.lastSyncAt != null
                      ? '上次同步 ${_shortDate(s!.lastSyncAt!)}'
                      : '未开启同步');
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => context.push('/sync'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: t.colors.borderStrong,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(fontSize: 12, color: t.colors.hint),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  String _shortDate(DateTime at) {
    final local = at.toLocal();
    return '${local.month}月${local.day}日';
  }
}

class _TodoCell extends StatelessWidget {
  const _TodoCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // 0 也显示，但整格灰化（契约 §3.1）。
    final muted = value == 0;
    final fg = muted ? t.colors.hint : color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radii.md),
        onTap: () => context.go('/library'),
        child: Ink(
          decoration: BoxDecoration(
            color: muted ? t.colors.surface2 : t.colors.surface,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: t.colors.cardLine),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  color: fg,
                ),
              ),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 11, color: t.colors.hint)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DueBars extends StatelessWidget {
  const _DueBars({required this.days, required this.onTap});

  final List<DayDue> days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final maxCount = days.fold(
      1,
      (value, day) => day.count > value ? day.count : value,
    );
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '未来 7 天到期',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
          const SizedBox(height: 10),
          // 大字号（1.3×/1.5×）下数字与星期文字会变高；固定 104 高会把
          // 列里的 Text 挤出底部（实测 1.3× 溢出 8px）。这里改为最小高度：
          // 正常字号仍是 104（与原型一致），字号放大时整块自然长高。
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 104),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${days[i].count}',
                            style: TextStyle(
                              fontSize: 10,
                              color: t.colors.hint,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 58 * days[i].count / maxCount < 2
                                ? 2
                                : 58 * days[i].count / maxCount,
                            decoration: BoxDecoration(
                              color: i == 0
                                  ? t.colors.accent
                                  : t.colors.accentSoft,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            i == 0 ? '今天' : (i == 1 ? '明天' : '+$i'),
                            style: TextStyle(
                              fontSize: 10,
                              color: t.colors.hint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 近 30 天热力：7 列 × 5 行，周一起，橙色 4 级，无图例（契约 §7.22）。
class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.days, required this.onTap});

  final List<DayStat?> days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    const weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];
    final maxTotal = days.fold<int>(
      1,
      (value, day) => (day != null && day.total > value) ? day.total : value,
    );
    int level(DayStat day) {
      if (day.total == 0) return 0;
      final ratio = day.total / maxTotal;
      if (ratio <= 0.25) return 1;
      if (ratio <= 0.55) return 2;
      if (ratio <= 0.85) return 3;
      return 4;
    }

    final cells = <Widget>[];
    for (var row = 0; row < 5; row++) {
      cells.add(
        Row(
          children: [
            for (var col = 0; col < 7; col++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: _heatCell(t, days, row, col, level),
                ),
              ),
          ],
        ),
      );
    }

    // 热力图对读屏用户来说是一堆没有意义的格子与星期缩写。
    // 整块做成一个语义节点，直接报「近 30 天共复习 N 次，其中 M 天有复习」，
    // 并把里面的格子/星期标签从语义树里排除。
    final activeDays = days.where((d) => d != null && d.total > 0).length;
    final totalReps = days.fold<int>(0, (sum, d) => sum + (d?.total ?? 0));

    return Semantics(
      button: true,
      label: '近 30 天共复习 $totalReps 次，其中 $activeDays 天有复习。点按查看统计',
      excludeSemantics: true,
      child: PaperCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '近 30 天',
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final label in weekdayLabels)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(fontSize: 9, color: t.colors.hint),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            ...cells,
          ],
        ),
      ),
    );
  }

  Widget _heatCell(
    PaperTheme t,
    List<DayStat?> days,
    int row,
    int col,
    int Function(DayStat) level,
  ) {
    // 数据按「周一为第 0 列」排好：index = row * 7 + col，两端补 null。
    final index = row * 7 + col;
    if (index >= days.length || days[index] == null) {
      return Container(
        height: 18,
        decoration: BoxDecoration(
          color: t.colors.heat[0].withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: t.colors.heatCellBorder),
        ),
      );
    }
    final day = days[index]!;
    return Tooltip(
      message: '${day.localDate.month}月${day.localDate.day}日 · ${day.total} 张',
      waitDuration: const Duration(milliseconds: 400),
      child: Container(
        height: 18,
        decoration: BoxDecoration(
          color: t.colors.heat[level(day).clamp(0, 4)],
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: t.colors.heatCellBorder),
        ),
      ),
    );
  }
}
