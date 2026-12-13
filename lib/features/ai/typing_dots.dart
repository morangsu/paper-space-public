import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';

/// 三点跳动动画：AI 正在生成时的等待指示。
///
/// 为什么不用 [CircularProgressIndicator]：转圈会让整页看起来在「加载」，
/// 而这里实际是在等一段文字流式出现。三点依次亮起更接近打字机直觉，
/// 也更容易和「已停止」状态区分。
///
/// 无障碍：动画本身不传达信息，语义标签放在外层气泡上（「AI 正在回答」）。
class TypingDots extends StatefulWidget {
  const TypingDots({
    super.key,
    this.dotSize = 6,
    this.gap = 4,
    this.reduceMotion,
  });

  final double dotSize;
  final double gap;

  /// 是否减少动效；null 时读系统无障碍设置。显式传入便于测试与预览。
  final bool? reduceMotion;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // 减少动效时退化为静态三点，避免给前庭敏感用户持续动画。
    final reduceMotion =
        widget.reduceMotion ??
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (reduceMotion) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) SizedBox(width: widget.gap),
            _dot(t.colors.text3),
          ],
        ],
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = _controller.value * 3;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) SizedBox(width: widget.gap),
              _dot(t.colors.text3, _opacityFor(progress, i)),
            ],
          ],
        );
      },
    );
  }

  /// 每个点在轮到自己时亮到 1，其余时间回落；错开 1/3 个周期。
  double _opacityFor(double progress, int index) {
    final distance = (progress - index).abs();
    final normalized = distance > 1 ? 2 - distance : distance;
    return (1 - normalized).clamp(0.25, 1.0);
  }

  Widget _dot(Color color, [double opacity = 1]) {
    return Opacity(
      opacity: opacity,
      child: Container(
        width: widget.dotSize,
        height: widget.dotSize,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
