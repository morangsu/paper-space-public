import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'media_store.dart';

/// 模板里的一个音频字段（v3.2 契约 §2.12）。
///
/// **只做导入保留**：从文件里挑一个已有音频（mp3 / m4a / ogg / wav），
/// 不做录音、不做裁剪、不做变速、不做 TTS——这是契约明确划掉的部分。
/// 音频字段正常只在导入 apkg 时自动带；这里给的是「手动补一条」的入口。
class AudioFieldEditor extends StatelessWidget {
  const AudioFieldEditor({
    super.key,
    required this.label,
    required this.value,
    required this.store,
    required this.onChanged,
  });

  final String label;

  /// 空串表示还没选；否则是 `media:<name>`。
  final String value;
  final MediaStore store;
  final ValueChanged<String> onChanged;

  static const _audioExtensions = ['mp3', 'm4a', 'aac', 'ogg', 'wav', 'opus'];

  Future<void> _pick(BuildContext context) async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _audioExtensions,
      );
      if (picked.isEmpty) return;
      final path = picked.first.path;
      if (path == null) return;
      final ref = await store.import(path);
      onChanged(ref);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('选音频失败：$e')));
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
          icon: const Icon(Icons.audio_file_outlined, size: 18),
          label: Text('添加音频（$label）'),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.audio_file, size: 18, color: t.colors.accentStrong),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              MediaStore.refToName(value) ?? value,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: t.colors.text3),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '移除音频',
            onPressed: () => onChanged(''),
            icon: const Icon(Icons.close, size: 16),
          ),
        ],
      ),
    );
  }
}
