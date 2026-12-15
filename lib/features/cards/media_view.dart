import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'media_store.dart';

/// 复习页/详情页里的图片渲染（v3.1.1 契约 §2.10）。
///
/// 规则：按宽度自适应，**最大高度约 40% 屏高**；
/// 加载失败显示斜纹底 + 「图片加载失败 · 点击重试」。
class MediaImage extends StatefulWidget {
  const MediaImage({
    super.key,
    required this.value,
    required this.store,
    required this.semanticsLabel,
    this.thumbnail = false,
  });

  /// `media:<name>` 引用。
  final String value;
  final MediaStore store;

  /// 契约要求：图片必须有语义标签，读屏不能只念「图片」。
  final String semanticsLabel;

  /// 卡库列表用的 44×44 小缩略图。
  final bool thumbnail;

  @override
  State<MediaImage> createState() => _MediaImageState();
}

class _MediaImageState extends State<MediaImage> {
  late Future<File?> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.store.resolve(widget.value);
  }

  @override
  void didUpdateWidget(MediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _future = widget.store.resolve(widget.value);
    }
  }

  void _retry() {
    setState(() => _future = widget.store.resolve(widget.value));
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    if (widget.thumbnail) {
      return FutureBuilder<File?>(
        future: _future,
        builder: (context, snapshot) {
          final file = snapshot.data;
          if (file == null) {
            return Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: t.colors.surface2,
                borderRadius: BorderRadius.circular(t.radii.sm),
                border: Border.all(color: t.colors.border),
              ),
              child: Icon(
                Icons.image_not_supported_outlined,
                size: 18,
                color: t.colors.hint,
              ),
            );
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(t.radii.sm),
            child: Image.file(
              file,
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              semanticLabel: widget.semanticsLabel,
            ),
          );
        },
      );
    }

    return FutureBuilder<File?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final file = snapshot.data;
        if (file == null) {
          return _FailedImageBlock(label: widget.semanticsLabel, onRetry: _retry);
        }
        // 契约 §2.10：最大高度约 40% 屏高。
        final maxHeight = MediaQuery.sizeOf(context).height * 0.4;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radii.md),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Image.file(
                file,
                fit: BoxFit.contain,
                semanticLabel: widget.semanticsLabel,
                errorBuilder: (context, error, stack) =>
                    _FailedImageBlock(
                      label: widget.semanticsLabel,
                      onRetry: _retry,
                    ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 加载失败：斜纹底 + 「图片加载失败 · 点击重试」。
class _FailedImageBlock extends StatelessWidget {
  const _FailedImageBlock({required this.label, required this.onRetry});

  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Semantics(
      label: '$label 加载失败',
      button: true,
      child: InkWell(
        onTap: onRetry,
        child: Container(
          height: 120,
          margin: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: t.colors.surface2,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: t.colors.border),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.image_not_supported_outlined,
                  size: 24,
                  color: t.colors.hint,
                ),
                const SizedBox(height: 6),
                Text(
                  '图片加载失败 · 点击重试',
                  style: TextStyle(fontSize: 12, color: t.colors.hint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}