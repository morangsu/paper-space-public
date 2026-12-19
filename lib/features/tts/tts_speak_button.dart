import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../cards/models.dart';

/// 当前卡片/当前面的朗读按钮。再按一次停止。
class TtsSpeakButton extends ConsumerWidget {
  const TtsSpeakButton({
    super.key,
    required this.card,
    required this.showAnswer,
  });

  final CardItem card;
  final bool showAnswer;

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final service = ref.read(ttsServiceProvider);
    if (service.status.busy) {
      await service.stop();
      return;
    }
    try {
      await service.speakCard(card, answer: showAnswer);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(ttsServiceProvider);
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final busy = service.status.busy;
        return IconButton(
          key: const ValueKey('tts-speak-button'),
          tooltip: busy ? '停止朗读' : (showAnswer ? '朗读答案' : '朗读题目'),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          onPressed: () => _toggle(context, ref),
          icon: Icon(
            busy ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
            size: 18,
          ),
        );
      },
    );
  }
}
