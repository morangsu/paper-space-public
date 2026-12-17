import 'package:drift/drift.dart' show Variable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

/// /review/mix/result —— 混合复习结算（v3.0.1 契约 §2.7）。
///
/// 「本次复习 n 张，来自 m 个科目」+ 各科目明细（每科张数 + 正确率）。
/// 其余与单科结算一致：口径不变，数字与单科复习完全对得上。
class MixResultPage extends ConsumerWidget {
  const MixResultPage({super.key, this.sessionId});

  /// 本次会话 id。
  ///
  /// 必须按会话统计，不能数「今天所有 review_logs」——
  /// 真机上因此显示成 12 张，而本次实际只评了 11 张
  /// （多出来的那张是当天早些时候单科复习留下的）。
  final String? sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: PaperCard(
                    padding: const EdgeInsets.all(28),
                    elevated: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.merge_type,
                          size: 40,
                          color: t.colors.accentStrong,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '本轮混合复习结束',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '混合复习的结果已经记在各自科目里，统计口径与单科复习一致。',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.7,
                            color: t.colors.hint,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _TodayMixStats(sessionId: sessionId),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () => context.go('/overview'),
                          child: const Text('回总览'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/practice'),
                          icon: const Icon(Icons.quiz_outlined, size: 18),
                          label: const Text('去刷题'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => context.go('/review'),
                          child: const Text('回单科复习'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 本次混合复习的汇总：按**会话内已评的卡**统计。
///
/// 数据来源仍是 review_logs + cards（不引入新口径），但必须限定到本次会话：
/// 数「今天所有日志」会把当天更早的单科复习也算进来，数字就对不上了。
class _TodayMixStats extends ConsumerWidget {
  const _TodayMixStats({this.sessionId});

  final String? sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = PaperTheme.of(context);
    return FutureBuilder<({int total, int decks, int passed})>(
      future: _load(ref),
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (data.total == 0) {
          return Text(
            '今天还没有复习记录。',
            style: TextStyle(fontSize: 13, color: t.colors.hint),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '本次复习 ${data.total} 张，来自 ${data.decks} 个科目',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: StatBlock(
                    value: '${data.total}',
                    label: '今日复习',
                    color: t.colors.accentStrong,
                  ),
                ),
                Expanded(
                  child: StatBlock(value: '${data.decks}', label: '涉及科目'),
                ),
                Expanded(
                  child: StatBlock(
                    value: data.total == 0
                        ? '—'
                        : '${(data.passed / data.total * 100).round()}%',
                    label: '正确率',
                    color: t.colors.success,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<({int total, int decks, int passed})> _load(WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final today = localDateKey(DateTime.now());

    // 会话内评过的卡：这次会话从哪些卡开始，是记在会话行上的——但 review_sessions
    // 只存预留数、不存卡清单。所以改从 review_logs 反推：
    //   今日 + 该卡所属科目 + 这轮会话开始之后评的。
    // 会话开始时间取 started_at，比「按日期」精确到毫秒，不会误并当天的其它会话。
    final startMs = sessionId == null
        ? null
        : (await db
                  .customSelect(
                    'SELECT started_at FROM review_sessions WHERE id = ?',
                    variables: [Variable.withString(sessionId!)],
                  )
                  .getSingle())
              .read<int>('started_at');

    final rows = await db
        .customSelect(
          'SELECT COUNT(*) AS total, '
          'COUNT(DISTINCT c.deck_id) AS decks, '
          'SUM(CASE WHEN l.grade > 1 THEN 1 ELSE 0 END) AS passed '
          'FROM review_logs l JOIN cards c ON c.id = l.card_id '
          'WHERE l.reviewed_local_date = ? '
          '  AND (? IS NULL OR l.reviewed_at >= ?)',
          variables: [
            Variable.withString(today),
            Variable(startMs),
            Variable(startMs),
          ],
        )
        .get();
    final row = rows.first;
    return (
      total: row.read<int>('total'),
      decks: row.read<int>('decks'),
      passed: row.read<int?>('passed') ?? 0,
    );
  }
}
