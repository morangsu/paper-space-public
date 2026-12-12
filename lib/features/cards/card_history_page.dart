import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../review/fsrs.dart';
import 'card_history_repository.dart';

/// /card/:id/history：单卡复习历史（只读，附录 D）。
class CardHistoryPage extends ConsumerStatefulWidget {
  const CardHistoryPage({super.key, required this.cardId});

  final int cardId;

  @override
  ConsumerState<CardHistoryPage> createState() => _CardHistoryPageState();
}

class _CardHistoryPageState extends ConsumerState<CardHistoryPage> {
  Future<CardHistory?>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _future = ref.read(cardHistoryRepositoryProvider).load(widget.cardId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: AppStrings.historyTitle,
                  subtitle: '这张卡的全部评分记录',
                  showBack: true,
                ),
                Expanded(
                  child: FutureBuilder<CardHistory?>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData &&
                          snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final history = snapshot.data;
                      if (history == null) {
                        return const EmptyState(title: '卡片不存在或已删除');
                      }
                      return ListView(
                        padding: contentPadding(context, bottom: 32),
                        children: [
                          _summary(t, history),
                          const SizedBox(height: 16),
                          if (history.isEmpty)
                            EmptyState(
                              icon: Icons.history,
                              title: AppStrings.historyEmpty,
                              hint: '回到复习页评一次分，这里就会出现记录。',
                            )
                          else ...[
                            Text(
                              '时间线（最近在前）',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final entry in history.entries) ...[
                              _HistoryTile(entry: entry),
                              const SizedBox(height: 8),
                            ],
                            if (history.truncated)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '只显示最近 ${history.entries.length} 条，共 ${history.total} 条。',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: t.colors.hint,
                                  ),
                                ),
                              ),
                          ],
                        ],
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

  Widget _summary(PaperTheme t, CardHistory history) {
    final card = history.card;
    final last = history.entries.isEmpty
        ? null
        : history.entries.first.reviewedAt;
    final rate = history.lapseRate;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            card.front,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StatBlock(value: '${history.total}', label: '复习次数'),
              ),
              Expanded(
                child: StatBlock(
                  value: rate == null ? '—' : '${(rate * 100).round()}%',
                  label: '遗忘率',
                  color: t.colors.danger,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: card.stability <= 0
                      ? '—'
                      : card.stability.toStringAsFixed(2),
                  label: '当前 S',
                  color: t.colors.accentStrong,
                ),
              ),
              Expanded(
                child: StatBlock(
                  value: card.difficulty <= 0
                      ? '—'
                      : card.difficulty.toStringAsFixed(2),
                  label: '当前 D',
                ),
              ),
            ],
          ),
          if (last != null) ...[
            const SizedBox(height: 8),
            Text(
              '上次复习：${_relativeDay(last)} ${DateFormat('HH:mm').format(last.toLocal())}',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
          ],
        ],
      ),
    );
  }

  static String _relativeDay(DateTime at) {
    final diff = localCalendarDaysBetween(at, DateTime.now()).round();
    if (diff <= -2) return '${-diff} 天前';
    if (diff == -1) return '昨天';
    if (diff == 0) return '今天';
    return '未来';
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry});

  final CardHistoryEntry entry;

  Color _gradeColor(PaperTheme t) => switch (entry.grade) {
    Grade.again => t.colors.danger,
    Grade.hard => t.colors.warning,
    Grade.good => t.colors.success,
    Grade.easy => t.colors.accentStrong,
  };

  String get _intervalLabel {
    final days = entry.scheduledDays;
    if (days == null) return '—';
    if (days < 1) {
      return shortIntervalLabel(Duration(seconds: (days * 86400).round()));
    }
    return dayIntervalLabel(days);
  }

  /// 今天/昨天只显示时刻，更早显示「月-日 时:分 · N 天前」，避免「今天 12-12」这种重复。
  String get _timeLabel {
    final diff = localCalendarDaysBetween(
      entry.reviewedAt,
      DateTime.now(),
    ).round();
    final time = DateFormat('HH:mm').format(entry.reviewedAt.toLocal());
    if (diff == 0) return '今天 $time';
    if (diff == -1) return '昨天 $time';
    return '${DateFormat('MM-dd HH:mm').format(entry.reviewedAt.toLocal())} · ${-diff} 天前';
  }

  String get _durationLabel {
    final seconds = entry.elapsedMs / 1000.0;
    if (seconds < 60) return '${seconds.toStringAsFixed(1)} 秒';
    return '${(seconds / 60).toStringAsFixed(1)} 分钟';
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final color = _gradeColor(t);
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 3),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      entry.grade.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _timeLabel,
                      style: TextStyle(fontSize: 11, color: t.colors.hint),
                    ),
                    const Spacer(),
                    Text(
                      _intervalLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.stateBefore.label} → ${entry.stateAfter.label} · S ${entry.stabilityAfter.toStringAsFixed(2)} · D ${entry.difficultyAfter.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 11, color: t.colors.text3),
                ),
                const SizedBox(height: 2),
                Text(
                  '间隔 $_intervalLabel · 用时 $_durationLabel · elapsed ${entry.elapsedDays.toStringAsFixed(0)} 天',
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
