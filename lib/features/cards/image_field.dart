import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'media_store.dart';

/// 模板里的一个图片字段（v3.1.1 契约 §2.8 / §2.10）。
///
/// 一个字段**一张图**（契约明确的简化），缩略图 + 右上角 × 删除。
/// v3.1 不做裁剪。
class ImageFieldEditor extends StatelessWidget {
  const ImageFieldEditor({
    super.key,
    required this.label,
    required this.value,
    required this.store,
    required this.onChanged,
  });

  final String label;

  /// 当前值：空串表示还没选，否则是 `media:<name>` 引用。
  final String value;
  final MediaStore store;
  final ValueChanged<String> onChanged;

  Future<void> _pick(BuildContext context) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        // 不裁剪，但压一下尺寸：原图动辄几 MB，进备份后同步包会大到不可用。
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final ref = await store.import(picked.path);
      onChanged(ref);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('选图失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    if (value.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () => _pick(context),
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: Text('添加图片（$label）'),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: FutureBuilder<File?>(
        future: store.resolve(value),
        builder: (context, snapshot) {
          final file = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(
              width: 120,
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (file == null) {
            return _FailedThumb(onRetry: () => _pick(context));
          }
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(t.radii.md),
                child: Image.file(
                  file,
                  width: 120,
                  height: 120,
                  fit: BoxFit.cover,
                  // 契约 §2.10：图片必须有语义标签，否则读屏用户只听到「图片」。
                  semanticLabel: label,
                  errorBuilder: (context, error, stack) =>
                      _FailedThumb(onRetry: () => _pick(context)),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onChanged(''),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.close, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 加载失败态：斜纹底 + 「图片加载失败 · 点击重试」（契约 §2.10）。
class _FailedThumb extends StatelessWidget {
  const _FailedThumb({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return InkWell(
      onTap: onRetry,
      child: Container(
        width: 120,
        height: 120,
        decoration: BoxDecoration(
          color: t.colors.surface2,
          borderRadius: BorderRadius.circular(t.radii.md),
          border: Border.all(color: t.colors.border),
        ),
        child: Center(
          child: Text(
            '图片加载失败\n点击重试',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ),
      ),
    );
  }
}