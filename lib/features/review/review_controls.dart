import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/models.dart';
import 'fsrs.dart';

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
    this.keyPrefix = '',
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

  /// Key 前缀，用来区分两个页面的同名元素（测试按它找）。
  /// 单科空串 → `show-answer`；混合传 `mix-` → `mix-show-answer`。
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);

    // 选择题还没选时不给评分：先让用户选。
    if (card.modelType == NoteModelType.choice && selectedOption == null) {
      return Center(
        child: Text(
          '选一个选项后评分',
          style: TextStyle(fontSize: 12, color: t.colors.hint),
        ),
      );
    }

    final suggested = card.modelType == NoteModelType.choice &&
            selectedOption != null
        ? (selectedOption == card.choiceAnswer ? Grade.good : Grade.again)
        : null;

    final panel = showAnswer
        ? _ratingBar(context, t, suggested)
        : _showAnswerButton();

    if (reduceMotion) return panel;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: panel,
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
        child: const Text(AppStrings.showAnswer),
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
