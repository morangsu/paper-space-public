import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';

/// 复习页共用的小部件（v3.8）。
///
/// 原本这些在单科复习页和混合复习页里各有一份逐字相同的拷贝：
/// `_TypeChip`/`_MixTypeChip`、`_FaceChip`/`_MixFaceChip`、
/// `_ChoiceOption`/`_MixChoiceOption`。合并后只此一份。

/// 卡型切换条上的小胶囊（全部 / 正反面 / 填空 / 选择 / 自定义）。
///
/// 字号 10 + 内边距 7 + 间距 5 必须与 `CardStageHeader` 里的量宽常数一致，
/// 否则换行判断会算错（v3.8 真机踩到：按 11 号字算宽度，实际渲染更宽，
/// 5 个胶囊折成三行）。
class ReviewTypeChip extends StatelessWidget {
  const ReviewTypeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? t.colors.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? t.colors.accent.withValues(alpha: 0.45)
                  : t.colors.border,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: selected ? t.colors.accentStrong : t.colors.text3,
            ),
          ),
        ),
      ),
    );
  }
}

/// 卡片顶栏的卡型 / 状态徽标。
class ReviewFaceChip extends StatelessWidget {
  const ReviewFaceChip({super.key, required this.label, this.soft = false});

  final String label;

  /// true = 次要徽标（状态），false = 主徽标（卡型）。
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: soft ? t.colors.surface2 : t.colors.accentSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            soft ? Icons.timelapse : Icons.description_outlined,
            size: 12,
            color: t.colors.hint,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: t.colors.text2,
            ),
          ),
        ],
      ),
    );
  }
}

/// 选择题的一个选项：未答时可选，答后标出对错。
class ReviewChoiceOption extends StatelessWidget {
  const ReviewChoiceOption({
    super.key,
    required this.index,
    required this.label,
    required this.answered,
    required this.selected,
    required this.correct,
    required this.wrongSelected,
    this.onTap,
  });

  final int index;
  final String label;
  final bool answered;
  final bool selected;
  final bool correct;
  final bool wrongSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final Color border;
    final Color background;
    final Color foreground;
    IconData? trailing;
    if (wrongSelected) {
      border = t.colors.danger;
      background = t.colors.danger.withValues(alpha: 0.10);
      foreground = t.colors.danger;
      trailing = Icons.close;
    } else if (correct) {
      border = t.colors.success;
      background = t.colors.success.withValues(alpha: 0.10);
      foreground = t.colors.success;
      trailing = Icons.check;
    } else if (selected) {
      border = t.colors.accentStrong;
      background = t.colors.accentSoft;
      foreground = t.colors.accentStrong;
    } else {
      border = t.colors.border;
      background = t.colors.surface2;
      foreground = t.colors.text2;
    }
    final emphasized = selected || correct || wrongSelected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radii.md),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: border, width: emphasized ? 2 : 1),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Text(
                  String.fromCharCode(65 + index),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: foreground,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Icon(trailing, size: 16, color: foreground),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
