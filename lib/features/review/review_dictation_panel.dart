import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/tokens.dart';
import '../cards/cloze_view.dart';
import '../cards/models.dart';
import 'review_input_mode.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// 复习页/混合复习页共用的默写、听写输入区。
///
/// 输入框本身由页面持有 controller，切换卡片时清空；提交后页面把
/// `submitted` 置为 true，底部操作区从「核对答案」换成四档评分。
class ReviewDictationPanel extends ConsumerStatefulWidget {
  const ReviewDictationPanel({
    super.key,
    required this.card,
    required this.content,
    required this.mode,
    required this.controller,
    required this.submitted,
    required this.correct,
    required this.ttsEnabled,
    required this.onSubmit,
    required this.onViewAnswer,
    required this.onPlay,
    required this.onOpenTts,
  });

  final CardItem card;
  final DictationContent content;
  final ReviewInputMode mode;
  final TextEditingController controller;

  /// 已提交/已查看答案；此时显示结果并锁定输入框。
  final bool submitted;

  /// null 表示用户直接看了答案（未提交答案）。
  final bool? correct;

  final bool ttsEnabled;
  final VoidCallback onSubmit;
  final VoidCallback onViewAnswer;

  /// 播放听写音频；slow=true 时使用较慢语速。
  final Future<void> Function({required bool slow}) onPlay;

  final VoidCallback onOpenTts;

  @override
  ConsumerState<ReviewDictationPanel> createState() =>
      _ReviewDictationPanelState();
}

class _ReviewDictationPanelState extends ConsumerState<ReviewDictationPanel> {
  String? _audioError;

  Future<void> _play({required bool slow}) async {
    setState(() => _audioError = null);
    try {
      await widget.onPlay(slow: slow);
    } catch (e) {
      if (!mounted) return;
      setState(() => _audioError = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final titleStyle = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(fontSize: 22, height: 1.6, fontWeight: FontWeight.w600);
    final service = ref.watch(ttsServiceProvider);
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final busy = service.status.busy;
        final showPrompt = !widget.mode.usesAudio && widget.content.hasPrompt;
        final action = _answerAction(widget.content.answerLabel);
        return Column(
          key: const ValueKey('dictation-panel'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.mode.usesAudio
                  ? '听音频，$action'
                  : (showPrompt ? '看题面，$action' : '根据记忆，$action'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: t.colors.hint,
              ),
            ),
            const SizedBox(height: 12),
            if (showPrompt) ...[
              if (widget.card.modelType == NoteModelType.custom)
                Text(widget.content.prompt, style: titleStyle)
              else if (widget.card.modelType == NoteModelType.choice)
                Text(widget.card.choiceQuestion, style: titleStyle)
              else
                ClozeAwareText(
                  card: widget.card,
                  showAnswer: false,
                  style: titleStyle,
                ),
              const SizedBox(height: 16),
            ],
            if (widget.mode.usesAudio) ...[
              _audioControls(busy),
              const SizedBox(height: 12),
            ],
            NativeTextField(
              key: const ValueKey('dictation-input'),
              controller: widget.controller,
              readOnly: widget.submitted,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.done,
              onSubmitted: widget.submitted ? null : (_) => widget.onSubmit(),
              style: const TextStyle(fontSize: 16, height: 1.5),
              decoration: InputDecoration(
                hintText: widget.mode.usesAudio ? '输入你听到的内容' : '输入答案',
                helperText: '忽略大小写、全半角与常见标点',
                filled: true,
                fillColor: t.colors.surface2,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(t.radii.md),
                  borderSide: BorderSide(color: t.colors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(t.radii.md),
                  borderSide: BorderSide(color: t.colors.accent),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(t.radii.md),
                ),
              ),
            ),
            if (widget.mode.usesAudio && _audioError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _audioError!,
                  style: TextStyle(fontSize: 12, color: t.colors.danger),
                ),
              ),
            if (widget.submitted) ...[
              const SizedBox(height: 12),
              _result(t),
            ] else ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const ValueKey('dictation-reveal'),
                  onPressed: widget.onViewAnswer,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: t.colors.text3,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  child: const Text('不会，直接看答案'),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _audioControls(bool busy) {
    final t = PaperTheme.of(context);
    if (!widget.ttsEnabled) {
      return Container(
        key: const ValueKey('dictation-tts-disabled'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: t.colors.surface2,
          borderRadius: BorderRadius.circular(t.radii.md),
          border: Border.all(color: t.colors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 16, color: t.colors.hint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '听写需要先启用朗读。',
                style: TextStyle(fontSize: 12, color: t.colors.text2),
              ),
            ),
            TextButton(
              key: const ValueKey('dictation-open-tts'),
              onPressed: widget.onOpenTts,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('去开启'),
            ),
          ],
        ),
      );
    }
    if (!widget.content.canListen) {
      return Text(
        '这张卡没有可朗读的文本。',
        style: TextStyle(fontSize: 12, color: t.colors.danger),
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('dictation-replay'),
            onPressed: busy ? null : () => _play(slow: false),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(fontSize: 12),
            ),
            icon: const Icon(Icons.replay, size: 16),
            label: const Text('重播'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('dictation-slow'),
            onPressed: busy ? null : () => _play(slow: true),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(fontSize: 12),
            ),
            icon: const Icon(Icons.slow_motion_video, size: 16),
            label: const Text('慢速'),
          ),
        ),
      ],
    );
  }

  Widget _result(PaperTheme t) {
    final correct = widget.correct;
    final wrong = correct == false;
    final looked = correct == null;
    final color = correct == true
        ? t.colors.success
        : (wrong ? t.colors.danger : t.colors.text3);
    final icon = correct == true
        ? Icons.check_circle_outline
        : (wrong ? Icons.cancel_outlined : Icons.visibility_outlined);
    final label = correct == true ? '正确' : (wrong ? '答错了' : '已查看答案');
    return Container(
      key: const ValueKey('dictation-result'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(t.radii.md),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
          if (!looked && correct == true) ...[
            const SizedBox(height: 4),
            Text(
              '答案：${widget.content.answer}',
              key: const ValueKey('dictation-correct-answer'),
              style: TextStyle(fontSize: 12, color: t.colors.text2),
            ),
          ] else ...[
            const SizedBox(height: 4),
            Text(
              '正确答案：${widget.content.answer}',
              key: const ValueKey('dictation-correct-answer'),
              style: TextStyle(fontSize: 12, color: t.colors.text2),
            ),
          ],
        ],
      ),
    );
  }

  String _answerAction(String label) {
    if (label == '空白') return '填写空白';
    return '写出$label';
  }
}
