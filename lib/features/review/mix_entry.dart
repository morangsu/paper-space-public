import 'package:drift/drift.dart' show Variable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/tokens.dart';

/// 「今天有几个科目有到期卡」——混合复习入口的显示条件（契约 §2.2）。
///
/// 必须 ≥2 才算：只有 1 个科目时混合与单科完全等价，给按钮只会让人困惑。
final mixAvailableDeckCountProvider = FutureProvider.autoDispose<int>((
  ref,
) async {
  final db = ref.watch(databaseProvider);
  // 依赖数据版本号：建卡/删卡/导入后自动重算，不用手动刷新。
  ref.watch(dataRevisionProvider);
  final now = DateTime.now();
  final nowMs = now.millisecondsSinceEpoch;
  final rows = await db
      .customSelect(
        'SELECT COUNT(DISTINCT deck_id) AS c FROM cards '
        'WHERE deleted_at IS NULL AND suspended = 0 '
        '  AND (buried_until IS NULL OR buried_until <= ?) '
        '  AND due <= ?',
        variables: [Variable.withInt(nowMs), Variable.withInt(nowMs)],
      )
      .get();
  return rows.first.read<int>('c');
});

/// 混合复习入口。数量不足时**整块不渲染**（不是禁用灰按钮）。
///
/// 灰按钮会让人反复点、以为坏了；条件不成立时这个功能就不该出现。
class MixEntry extends ConsumerWidget {
  const MixEntry({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync = ref.watch(mixAvailableDeckCountProvider);
    final count = countAsync.valueOrNull ?? 0;
    if (count < 2) return const SizedBox.shrink();
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => context.go('/review/mix'),
              icon: Icon(
                Icons.merge_type,
                size: 16,
                color: t.colors.accentStrong,
              ),
              label: Text(
                '混合复习（$count 科目）',
                style: TextStyle(fontSize: 13, color: t.colors.accentStrong),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: Size(0, compact ? 40 : 44),
                side: BorderSide(
                  color: t.colors.accent.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 复习页空态/顶栏里的入口：一句话 + 按钮。
class MixEntryInline extends ConsumerWidget {
  const MixEntryInline({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync = ref.watch(mixAvailableDeckCountProvider);
    final count = countAsync.valueOrNull ?? 0;
    if (count < 2) return const SizedBox.shrink();
    final t = PaperTheme.of(context);
    return OutlinedButton.icon(
      onPressed: () => context.go('/review/mix'),
      icon: Icon(Icons.merge_type, size: 16, color: t.colors.accentStrong),
      label: Text(
        '混合所有科目（$count）',
        style: TextStyle(fontSize: 13, color: t.colors.accentStrong),
      ),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: t.colors.accent.withValues(alpha: 0.45)),
      ),
    );
  }
}
