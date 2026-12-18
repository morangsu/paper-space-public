import 'package:material_ui/material_ui.dart';

import '../../core/option_order.dart';
import '../cards/models.dart';
import 'review_chips.dart';

/// 复习选择题的选项列表（单科复习与混合复习共用）。
///
/// 显示顺序可按同一全局“选项随机”开关打乱；字母跟着显示位置，
/// 回调给出的仍是**原始下标**，因此评分/调度/记录不受显示顺序影响。
class ReviewChoiceOptions extends StatelessWidget {
  const ReviewChoiceOptions({
    super.key,
    required this.card,
    required this.selectedOption,
    required this.shuffleOptions,
    required this.sessionSeed,
    required this.onSelected,
  });

  final CardItem card;

  /// 已选选项的原始下标；null = 尚未作答。
  final int? selectedOption;

  final bool shuffleOptions;

  /// 本轮复习的会话 id：保证同一轮内顺序稳定、断点恢复不重排。
  final String sessionSeed;

  /// 选择回调，参数是原始选项下标；已作答时传 null 禁用点击。
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final correctIndex = card.choiceOptions.isEmpty
        ? 0
        : card.choiceAnswer.clamp(0, card.choiceOptions.length - 1);
    final answered = selectedOption != null;
    final order = optionDisplayOrder(
      options: card.choiceOptions,
      seed: 'review:$sessionSeed:${card.id}',
      enabled: shuffleOptions,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var display = 0; display < order.length; display++) ...[
          Builder(
            builder: (context) {
              final original = originalOptionAt(order, display);
              return ReviewChoiceOption(
                // 字母跟随显示位置；选中态与判分仍用原始下标。
                index: display,
                label: card.choiceOptions[original],
                answered: answered,
                selected: selectedOption == original,
                correct: answered && original == correctIndex,
                wrongSelected:
                    answered &&
                    selectedOption == original &&
                    original != correctIndex,
                onTap: answered
                    ? null
                    : (onSelected == null ? null : () => onSelected!(original)),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
