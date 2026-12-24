import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'practice_ai_answer.dart';
import 'practice_models.dart';

/// 刷题页内的悬浮 AI 回答窗：可拖动标题栏移动、拖动右下角调整大小。
class PracticeAiAnswerPanel extends StatefulWidget {
  const PracticeAiAnswerPanel({
    super.key,
    required this.question,
    required this.answer,
    required this.loading,
    required this.error,
    required this.fromCache,
    required this.onClose,
    required this.onRetry,
    required this.onOpenSettings,
    required this.availableSize,
  });

  final PracticeQuestion question;
  final PracticeAiAnswer? answer;
  final bool loading;
  final String? error;
  final bool fromCache;
  final VoidCallback onClose;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  /// 悬浮窗所在 Stack 的可用尺寸（已扣除宽屏导航栏）。
  final Size availableSize;

  @override
  State<PracticeAiAnswerPanel> createState() => _PracticeAiAnswerPanelState();
}

class _PracticeAiAnswerPanelState extends State<PracticeAiAnswerPanel> {
  Rect? _rect;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rect ??= _initialRect(widget.availableSize);
  }

  Rect _initialRect(Size screen) {
    const margin = 12.0;
    // 宽屏时默认停在内容区右上角（标题栏右侧下方），窄屏时占满可用宽度。
    final width = screen.width >= 700
        ? math.min(440.0, screen.width * 0.43)
        : math.min(340.0, math.max(240.0, screen.width - margin * 2));
    final height = math.min(420.0, math.max(240.0, screen.height * 0.42));
    final left = math.max(margin, screen.width - width - margin);
    final top = math.max(96.0, math.min(160.0, screen.height * 0.18));
    return Rect.fromLTWH(left, top, width, height);
  }

  Rect _clamp(Rect rect, Size screen) {
    const margin = 8.0;
    final availWidth = math.max(1.0, screen.width - margin * 2);
    final availHeight = math.max(1.0, screen.height - margin * 2);
    final minWidth = math.min(260.0, availWidth);
    final minHeight = math.min(180.0, availHeight);
    final width = rect.width.clamp(minWidth, availWidth).toDouble();
    final height = rect.height.clamp(minHeight, availHeight).toDouble();
    final left = rect.left
        .clamp(margin, math.max(margin, screen.width - margin - width))
        .toDouble();
    final top = rect.top
        .clamp(margin, math.max(margin, screen.height - margin - height))
        .toDouble();
    return Rect.fromLTWH(left, top, width, height);
  }

  Rect _currentRect(Size screen) =>
      _clamp(_rect ?? _initialRect(screen), screen);

  void _onDrag(DragUpdateDetails details) {
    final screen = widget.availableSize;
    final current = _currentRect(screen);
    setState(() => _rect = _clamp(current.shift(details.delta), screen));
  }

  void _onResize(DragUpdateDetails details) {
    final screen = widget.availableSize;
    final current = _currentRect(screen);
    setState(() {
      _rect = _clamp(
        Rect.fromLTWH(
          current.left,
          current.top,
          current.width + details.delta.dx,
          current.height + details.delta.dy,
        ),
        screen,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final screen = widget.availableSize;
    final rect = _currentRect(screen);
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: PaperCard(
        key: const ValueKey('practice-ai-answer-panel'),
        elevated: true,
        padding: const EdgeInsets.fromLTRB(14, 8, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              key: const ValueKey('practice-ai-answer-drag'),
              behavior: HitTestBehavior.opaque,
              onPanUpdate: _onDrag,
              child: Row(
                children: [
                  Icon(Icons.drag_indicator, size: 18, color: t.colors.hint),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'AI 快速回答',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (widget.fromCache)
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: Text(
                        '缓存',
                        style: TextStyle(fontSize: 11, color: t.colors.hint),
                      ),
                    ),
                  IconButton(
                    key: const ValueKey('practice-ai-answer-reload'),
                    tooltip: '重新生成',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: widget.loading ? null : widget.onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                  IconButton(
                    key: const ValueKey('practice-ai-answer-close'),
                    tooltip: '关闭',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(right: 4, bottom: 14),
                    child: _body(t),
                  ),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Semantics(
                      label: '调整 AI 回答悬浮窗大小',
                      child: GestureDetector(
                        key: const ValueKey('practice-ai-answer-resize'),
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: _onResize,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.resizeDownRight,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              Icons.open_in_full,
                              size: 15,
                              color: t.colors.hint,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(PaperTheme t) {
    if (widget.loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Column(
          children: [
            CircularProgressIndicator(strokeWidth: 2.4),
            SizedBox(height: 10),
            Text('AI 正在回答…', style: TextStyle(fontSize: 12)),
          ],
        ),
      );
    }
    if (widget.error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.error!,
            style: TextStyle(fontSize: 13, color: t.colors.danger, height: 1.5),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: [
              TextButton(onPressed: widget.onRetry, child: const Text('重试')),
              TextButton(
                onPressed: widget.onOpenSettings,
                child: const Text('去设置 · AI'),
              ),
            ],
          ),
        ],
      );
    }
    final answer = widget.answer;
    if (answer == null ||
        (answer.answer.trim().isEmpty && answer.explanation.trim().isEmpty)) {
      return const Text('AI 没有返回内容', style: TextStyle(fontSize: 13));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.question.images.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '本题含图片，AI 仅根据文字部分回答。',
              style: TextStyle(fontSize: 11, color: t.colors.warning),
            ),
          ),
        if (answer.answer.trim().isNotEmpty) ...[
          Text(
            '答案',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: t.colors.accentStrong,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            answer.answer,
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 10),
        ],
        if (answer.explanation.trim().isNotEmpty) ...[
          Text(
            '解析',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: t.colors.accentStrong,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            answer.explanation,
            style: const TextStyle(fontSize: 13, height: 1.55),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'AI 生成，仅供参考',
          style: TextStyle(fontSize: 11, color: t.colors.hint),
        ),
      ],
    );
  }
}
