import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/models.dart';
import 'fsrs.dart';
import 'review_input_mode.dart';

/// 复习页底部的操作区（v3.8）。
///
/// 为什么抽出来：单科复习页与混合复习页原本各写一份 `_buildControls` /
/// `_showAnswerButton` / `_ratingBar`，三处加起来一百多行**逐字相同**的代码。
/// 代价是真实发生过的：v3.8 把「显示答案」按钮改成 80% 透明度时，
/// 单科页改了、混合页漏了，两页视觉立刻不一致——这种错在单测里也看不出来。
///
/// 现在两边共用这一份，改一次两页同时生效。
class ReviewControls extends StatelessWidget {
  const ReviewControls({
    super.key,
    required this.card,
    required this.selectedOption,
    required this.showAnswer,
    required this.reduceMotion,
    required this.onGrade,
    required this.onShowAnswer,
    required this.globalMode,
    required this.deckOverride,
    required this.onModeSelected,
    required this.onFollowGlobal,
    this.listeningEnabled = true,
    this.onUndo,
    this.keyPrefix = '',
    this.revealLabel = AppStrings.showAnswer,
    this.choiceSelectionEnabled = true,
    this.suggestedGrade,
  });

  /// 当前卡（决定要不要先选选项、以及建议评分）。
  final CardItem card;

  /// 选择题已选的选项下标；非选择题为 null。
  final int? selectedOption;

  /// 是否已经显示答案。
  final bool showAnswer;

  /// 系统「减少动态效果」开启时不做切换动画。
  final bool reduceMotion;

  /// 点了某一档。
  final void Function(Grade) onGrade;

  /// 点了「显示答案」。
  final VoidCallback onShowAnswer;

  /// 全局默认模式（设置 → 朗读与听写）。
  final ReviewInputMode globalMode;

  /// 当前科目覆盖的模式；null = 跟随 [globalMode]。
  final ReviewInputMode? deckOverride;

  /// 快速切换当前科目的模式。
  final ValueChanged<ReviewInputMode> onModeSelected;

  /// 清除当前科目覆盖，恢复跟随全局。
  final VoidCallback onFollowGlobal;

  /// 未启用朗读时禁用听写入口。
  final bool listeningEnabled;

  /// 点了右上角的「撤销」（v3.17）。
  ///
  /// 为空则不画。做成「显示答案按钮右上角的一小行字」，而不是原来的
  /// 卡片上方胶囊条：胶囊条会把卡片整体顶下去 44dp，对快速刷题的人是干扰。
  /// 这里固定在按钮上方右侧，卡片位置不动。
  final VoidCallback? onUndo;

  /// Key 前缀，用来区分两个页面的同名元素（测试按它找）。
  /// 单科空串 → `show-answer`；混合传 `mix-` → `mix-show-answer`。
  final String keyPrefix;

  /// 「显示答案」按钮文案；默写/听写为「核对答案」。
  final String revealLabel;

  /// 是否要求先选选项（选择题的旧流程）；默写/听写关闭。
  final bool choiceSelectionEnabled;

  /// 外部建议档位（默写/听写按核对结果提示）；为空时沿用选择题建议。
  final Grade? suggestedGrade;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);

    // 选择题还没选时不给评分：先让用户选。
    // v3.17：这一支也要带上撤销按钮——上一张刚评完、下一张恰好是选择题时，
    // 提前 return 会让撤销凭空消失（用户还没来得及撤）。
    final Widget? noSelectionHint =
        choiceSelectionEnabled &&
            card.modelType == NoteModelType.choice &&
            selectedOption == null
        ? Center(
            child: Text(
              '选一个选项后评分',
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          )
        : null;

    final suggested =
        suggestedGrade ??
        (choiceSelectionEnabled &&
                card.modelType == NoteModelType.choice &&
                selectedOption != null
            ? (selectedOption == card.choiceAnswer ? Grade.good : Grade.again)
            : null);

    final panel =
        noSelectionHint ??
        (showAnswer ? _ratingBar(context, t, suggested) : _showAnswerButton());

    // v3.17：撤销按钮挂在**显示答案按钮的右上角**，只是一个小字按钮：
    // 没有底色、没有图标、12 号灰字，比占满整宽的显示答案按钮小得多。
    // 放在 Column 里按钮位置不动（按钮在 card 底部，上方只是内容区让出一点），
    // 去掉原来「胶囊条 + AnimatedSize」的 44dp 位移与 150ms 动画。
    final body = reduceMotion
        ? panel
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: panel,
          );

    // 这一行**永远占位**（28dp）：撤销随评分出现、10 秒后消失，
    // 如果这一行按需显隐，下面的「显示答案 / 四档评分」就会上下跳 28dp——
    // v3.8 立下的规矩是按钮位置不动（手指记不住会点错档位）。
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 28,
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _ModeChip(
                        key: ValueKey('${keyPrefix}mode-global'),
                        label: deckOverride == null
                            ? '全局·${globalMode.label}'
                            : '全局',
                        selected: deckOverride == null,
                        onTap: deckOverride == null ? null : onFollowGlobal,
                      ),
                      const SizedBox(width: 4),
                      for (final mode in ReviewInputMode.values) ...[
                        _ModeChip(
                          key: ValueKey('${keyPrefix}mode-${mode.wire}'),
                          label: mode.label,
                          selected: deckOverride == mode,
                          onTap:
                              mode == ReviewInputMode.listening &&
                                  !listeningEnabled
                              ? null
                              : () => onModeSelected(mode),
                        ),
                        if (mode != ReviewInputMode.values.last)
                          const SizedBox(width: 4),
                      ],
                    ],
                  ),
                ),
              ),
              if (onUndo != null)
                TextButton(
                  key: ValueKey('${keyPrefix}undo'),
                  onPressed: onUndo,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: t.colors.text3,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  child: const Text('撤销'),
                ),
            ],
          ),
        ),
        body,
      ],
    );
  }

  /// 「显示答案」按钮（契约 §3.2：占满底部整宽）。
  ///
  /// v3.8 用户口径：降到 80% 不透明（只淡 20%），点击后仍然隐藏、
  /// 换成四档评分占同一块位置。注意这里只调透明度，不是换成次要按钮样式——
  /// 视觉上仍是一整块橙色底板，只是淡一点。
  Widget _showAnswerButton() => Opacity(
    key: ValueKey('${keyPrefix}show-answer'),
    opacity: 0.8,
    child: SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        onPressed: onShowAnswer,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        child: Text(revealLabel),
      ),
    ),
  );

  /// 四档评分：只显示档位词，不带预计间隔（契约 §7.9）；
  /// 统一浅底 + 同色系深字，良好用 heat[1] 浅桃底。
  Widget _ratingBar(BuildContext context, PaperTheme t, Grade? suggested) {
    final colors = <Grade, Color>{
      Grade.again: t.colors.danger,
      Grade.hard: t.colors.warning,
      Grade.good: t.colors.accentStrong,
      Grade.easy: t.colors.success,
    };
    return Row(
      key: ValueKey('${keyPrefix}ratings'),
      children: [
        for (final grade in Grade.values)
          GradeButton(
            label: grade.label,
            color: colors[grade]!,
            background: grade == Grade.good ? t.colors.heat[1] : null,
            highlighted: grade == suggested,
            onPressed: () => onGrade(grade),
          ),
      ],
    );
  }
}

/// 复习页底部的一键模式胶囊：全局 / 普通 / 默写 / 听写。
class _ModeChip extends StatelessWidget {
  const _ModeChip({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled || selected ? 1 : 0.45,
      child: Material(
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
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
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
      ),
    );
  }
}
