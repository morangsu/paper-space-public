import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'audio_bar.dart';
import 'cloze_view.dart';
import 'media_store.dart';
import 'media_view.dart';
import 'models.dart';
import 'templates.dart';

/// 按卡片类型渲染内容（v3.1.1 契约 §2.10）。
///
/// - 自定义模板卡：**按模板字段顺序**渲染，文本走 Text、图片走 MediaImage
/// - 其余卡型：沿用 ClozeAwareText（basic / cloze / choice 的老逻辑）
///
/// 复习页 / 卡片详情 / 卡库三处共用这一个入口，
/// 避免各写一套之后行为漂移。
class CardFieldsView extends StatelessWidget {
  const CardFieldsView({
    super.key,
    required this.card,
    required this.showAnswer,
    required this.store,
    this.textStyle,
    this.showFieldLabels = false,
    this.autoPlayAudio = false,
  });

  final CardItem card;
  final bool showAnswer;
  final MediaStore store;
  final TextStyle? textStyle;

  /// 详情页显示字段名标签；复习页不显示。
  final bool showFieldLabels;

  /// v3.2 契约 §2.12：正面音频自动播放（默认关）。
  ///
  /// 只有复习页正面会传 true；详情页/卡库永远不自动出声。
  final bool autoPlayAudio;

  @override
  Widget build(BuildContext context) {
    final snapshot = card.templateSnapshot;
    if (snapshot == null) {
      // 非自定义卡，或快照缺失的历史数据：走老路径。
      return ClozeAwareText(
        card: card,
        showAnswer: showAnswer,
        style: textStyle,
      );
    }
    final t = PaperTheme.of(context);
    final children = <Widget>[];
    for (final field in snapshot.fields) {
      final value = card.templateValues[field.key] ?? '';
      if (value.trim().isEmpty) continue;
      if (showFieldLabels) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              field.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: t.colors.text3,
              ),
            ),
          ),
        );
      }
      if (field.type == FieldType.image) {
        children.add(
          MediaImage(
            value: value,
            store: store,
            semanticsLabel: field.label,
          ),
        );
      } else if (field.type == FieldType.audio) {
        // v3.2 契约 §2.12：播放条**内联在卡片里**，题干下方。
        children.add(
          AudioBar(
            value: value,
            store: store,
            semanticsLabel: field.label,
            autoPlay: autoPlayAudio,
          ),
        );
      } else {
        children.add(
          Text(
            value,
            style: textStyle,
          ),
        );
      }
      children.add(const SizedBox(height: 10));
    }
    if (children.isEmpty) {
      return Text(
        '（这张卡没有内容）',
        style: TextStyle(fontSize: 13, color: t.colors.hint),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}