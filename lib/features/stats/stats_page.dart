import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../decks/deck_picker.dart';
import 'stats_repository.dart';

/// /stats：当前科目或全部科目的复习量与正确率概览（附录 C）。
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  /// null = 全部科目。
  int? _deckId;
  bool _scopeInitialized = false;
  Future<StatsSnapshot>? _future;
  List<DeckDue> _deckDue = const [];

  /// 展开的父科目（契约 §2.14「可展开子级明细」）。不持久化。
  final Set<int> _expandedDue = {};

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    ref.listen(dataRevisionProvider, (_, _) {
      if (_future != null) _reload();
    });
    final decksAsync = ref.watch(decksProvider);
    if (!decksAsync.isLoading && !_scopeInitialized) {
      _scopeInitialized = true;
      _deckId = ref.read(currentDeckProvider)?.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: AppStrings.statsTitle,
                  subtitle: '复习量与正确率',
                  showBack: true,
                  actions: [
                    IconButton(
                      tooltip: '刷新',
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Expanded(
                  child: FutureBuilder<StatsSnapshot>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final data = snapshot.data!;
                      return ContentWidth(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: PaperPill(
                                label: data.label,
                                icon: Icons.filter_alt_outlined,
                                selected: true,
                                trailingArrow: true,
                                onTap: _pickScope,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _todayCard(t, data),
                            const SizedBox(height: 12),
                            _streakCard(t, data),
                            const SizedBox(height: 16),
                            _volumeCard(t, data),
                            const SizedBox(height: 12),
                            _retentionCard(t, data),
                            const SizedBox(height: 12),
                            _dueCard(t, data),
                            const SizedBox(height: 12),
                            _deckDueCard(t),
                            const SizedBox(height: 12),
                            _stateCard(t, data),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickScope() async {
    final tree = ref.read(deckTreeProvider);
    // v3.3 契约 §2.14：「筛选器改树形」。全部科目仍然是第一项。
    final picked = await showDeckTreePicker(
      context,
      tree: tree,
      selectedId: _deckId,
      allowAll: true,
      title: '统计范围',
    );
    if (picked == null) return;
    _deckId = picked.isAll ? null : picked.deckId;
    _reload();
  }

  void _reload() {
    final now = DateTime.now();
    setState(() {
      // v3.3：选父科目 = 其下所有卡（契约 §2.14），范围交给树算。
      _future = ref.read(statsRepositoryProvider).load(
        deckId: _deckId,
        scopeIds: _deckId == null
            ? null
            : ref.read(deckTreeProvider).subtreeIds(_deckId!),
        now: now,
      );
    });
    // 第六块「各科待复习」永远按全部科目榜（不论当前统计范围）。
    ref
        .read(statsRepositoryProvider)
        .dueByDeck(now: now)
        .then(
          (rows) {
            if (mounted) setState(() => _deckDue = rows);
          },
          onError: (Object _) {
            if (mounted) setState(() => _deckDue = const <DeckDue>[]);
          },
        );
  }

  Widget _todayCard(PaperTheme t, StatsSnapshot data) {
    final today = data.days.isEmpty ? null : data.days.last;
    final total = today?.total ?? 0;
    final rate = total == 0 ? null : (1 - today!.again / total);
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.statsToday,
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StatBlock(
                  value: '${data.todayReview}/${data.reviewLimit ?? '—'}',
                  label: '复习',
                  color: t.colors.accentStrong,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: '${data.todayNew}/${data.newLimit ?? '—'}',
                  label: '新卡',
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: rate == null ? '—' : '${(rate * 100).round()}%',
                  label: '正确率',
                  color: t.colors.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _streakCard(PaperTheme t, StatsSnapshot data) {
    final retention = data.retention30;
    return PaperCard(
      child: Row(
        children: [
          Expanded(
            child: StatBlock(
              value: '${data.streak} 天',
              label: AppStrings.statsStreak,
              color: t.colors.warning,
            ),
          ),
          Container(width: 1, height: 34, color: t.colors.border),
          Expanded(
            child: StatBlock(
              value: retention == null ? '—' : '${(retention * 100).round()}%',
              label: '30 天记忆率',
              color: t.colors.success,
            ),
          ),
          Container(width: 1, height: 34, color: t.colors.border),
          Expanded(
            child: StatBlock(value: '${data.reviewTotal30}', label: '30 天复习次数'),
          ),
        ],
      ),
    );
  }

  Widget _volumeCard(PaperTheme t, StatsSnapshot data) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '近 30 天复习量',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
          const SizedBox(height: 12),
          _StackedBars(
            days: data.days,
            colors: [
              t.colors.danger,
              t.colors.warning,
              t.colors.success,
              t.colors.accentStrong,
            ],
          ),
          const SizedBox(height: 8),
          // 1.3 倍字号下四段图例 + 右侧说明会横向溢出 19px，改成可换行的 Wrap。
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Legend(color: t.colors.danger, label: '重来'),
              _Legend(color: t.colors.warning, label: '困难'),
              _Legend(color: t.colors.success, label: '良好'),
              _Legend(color: t.colors.accentStrong, label: '简单'),
              Text(
                '30 天前 → 今天',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _retentionCard(PaperTheme t, StatsSnapshot data) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '近 30 天正确率趋势',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const Spacer(),
              Text(
                '基线 90%',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 88,
            child: CustomPaint(
              painter: _RetentionPainter(
                days: data.days,
                line: t.colors.accent,
                baseline: t.colors.border,
              ),
              size: Size.infinite,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dueCard(PaperTheme t, StatsSnapshot data) {
    final maxCount = data.dueNext7.fold(
      1,
      (value, day) => math.max(value, day.count),
    );
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '未来 7 天到期',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
          const SizedBox(height: 12),
          SizedBox(
            // 列内容 = 计数 14 + 间距 4 + 柱 64 + 间距 6 + 标签 14，留 26 余量避免字体度量差异溢出。
            height: 126,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < data.dueNext7.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${data.dueNext7[i].count}',
                            style: TextStyle(
                              fontSize: 10,
                              color: t.colors.hint,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: math.max(
                              2,
                              64 * data.dueNext7[i].count / maxCount,
                            ),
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

  /// 契约 §7.17：统计第 6 块 = 各科待复习（条形榜，可点跳科目详情）。
  Widget _deckDueCard(PaperTheme t) {
    final maxCount = _deckDue.fold<int>(1, (v, d) => d.count > v ? d.count : v);
    final total = _deckDue.fold<int>(0, (v, d) => v + d.count);
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '各科待复习',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const Spacer(),
              Text(
                '共 $total 张',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_deckDue.isEmpty)
            Text('还没有科目', style: TextStyle(fontSize: 12, color: t.colors.hint))
          else
            for (final item in _deckDue) ...[
              // v3.3 契约 §2.14：按父级聚合，父行可展开看子级明细。
              _DeckDueRow(
                item: item,
                maxCount: maxCount,
                expanded: _expandedDue.contains(item.deckId),
                onToggle: item.hasChildren
                    ? () => setState(() {
                        if (!_expandedDue.remove(item.deckId)) {
                          _expandedDue.add(item.deckId);
                        }
                      })
                    : null,
                onTap: () => context.push('/deck/${item.deckId}'),
              ),
              if (_expandedDue.contains(item.deckId))
                for (final child in item.flatChildren) ...[
                  // 第一个是父自己那一科（合计减掉各子），缩进一级显示。
                  Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: _DeckDueRow(
                      item: child,
                      maxCount: maxCount,
                      indent: true,
                      onTap: () => context.push('/deck/${child.deckId}'),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _stateCard(PaperTheme t, StatsSnapshot data) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('卡片状态', style: TextStyle(fontSize: 12, color: t.colors.hint)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StatBlock(value: '${data.total}', label: '总卡片'),
              ),
              Expanded(
                child: StatBlock(
                  value: '${data.newCards}',
                  label: '新卡',
                  color: t.colors.accentStrong,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: '${data.learning}',
                  label: '学习中',
                  color: t.colors.warning,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: '${data.reviewCards}',
                  label: '复习',
                  color: t.colors.success,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: '${data.relearning}',
                  label: '重学',
                  color: t.colors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '按 ${data.label} 统计；回收站与挂起的卡片不计入。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ],
      ),
    );
  }
}

class _DeckDueRow extends StatelessWidget {
  const _DeckDueRow({
    required this.item,
    required this.maxCount,
    required this.onTap,
    this.onToggle,
    this.expanded = false,
    this.indent = false,
  });

  final DeckDue item;
  final int maxCount;
  final VoidCallback onTap;

  /// 父行的展开开关；子行为 null（没有下一层）。
  final VoidCallback? onToggle;
  final bool expanded;

  /// 子级明细行：右侧数字降一级强调，名字前不重复画箭头。
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final ratio = maxCount <= 0 ? 0.0 : (item.count / maxCount).clamp(0.0, 1.0);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radii.sm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            children: [
              if (onToggle != null)
                IconButton(
                  tooltip: expanded ? '收起子科目' : '展开子科目',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  onPressed: onToggle,
                  icon: Icon(
                    expanded ? Icons.expand_more : Icons.chevron_right,
                    size: 16,
                    color: t.colors.hint,
                  ),
                )
              else
                SizedBox(width: indent ? 24 : 0),
              SizedBox(
                width: indent ? 108 : 84,
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: indent ? 11 : 12,
                    color: indent ? t.colors.hint : t.colors.text2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    backgroundColor: t.colors.progress,
                    valueColor: AlwaysStoppedAnimation(t.colors.accent),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 32,
                child: Text(
                  '${item.count}',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: item.count == 0
                        ? t.colors.hint
                        : t.colors.accentStrong,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11, color: t.colors.hint)),
      ],
    );
  }
}

class _StackedBars extends StatelessWidget {
  const _StackedBars({required this.days, required this.colors});

  final List<DayStat> days;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final maxTotal = days.fold(1, (value, day) => math.max(value, day.total));
    return SizedBox(
      height: 110,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final day in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var grade = 0; grade < 4; grade++)
                      if (_count(day, grade) > 0)
                        Container(
                          height: math.max(
                            1.5,
                            96 * _count(day, grade) / maxTotal,
                          ),
                          color: colors[grade],
                        ),
                    if (day.total == 0)
                      Container(height: 2, color: t.colors.border),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  int _count(DayStat day, int grade) => switch (grade) {
    0 => day.again,
    1 => day.hard,
    2 => day.good,
    _ => day.easy,
  };
}

class _RetentionPainter extends CustomPainter {
  _RetentionPainter({
    required this.days,
    required this.line,
    required this.baseline,
  });

  final List<DayStat> days;
  final Color line;
  final Color baseline;

  @override
  void paint(Canvas canvas, Size size) {
    const minRate = 0.5;
    double yFor(double rate) {
      final clamped = rate.clamp(minRate, 1.0);
      return size.height - (clamped - minRate) / (1 - minRate) * size.height;
    }

    final grid = Paint()
      ..color = baseline
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, yFor(0.9)), Offset(size.width, yFor(0.9)), grid);
    if (days.isEmpty) return;

    final step = size.width / math.max(1, days.length - 1);
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    var started = false;
    final path = Path();
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      if (day.total == 0) {
        started = false;
        continue;
      }
      final point = Offset(i * step, yFor(1 - day.again / day.total));
      if (!started) {
        path.moveTo(point.dx, point.dy);
        started = true;
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(path, stroke);

    final dot = Paint()..color = line;
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      if (day.total == 0) continue;
      canvas.drawCircle(
        Offset(i * step, yFor(1 - day.again / day.total)),
        1.8,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RetentionPainter oldDelegate) =>
      oldDelegate.days != days || oldDelegate.line != line;
}
