import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'templates.dart';

/// 新建 / 编辑模板的对话框（v3.1 契约 §2.9）。
///
/// 只负责收集，不写库——写库与刷新由调用方做。
class TemplateEditorDialog extends StatefulWidget {
  const TemplateEditorDialog({super.key, this.base});

  /// 编辑或「以此为模板新建」时的原型；null 表示全新建。
  final CardTemplate? base;

  @override
  State<TemplateEditorDialog> createState() => _TemplateEditorDialogState();
}

class _TemplateEditorDialogState extends State<TemplateEditorDialog> {
  late final TextEditingController _name;
  late List<_FieldDraft> _fields;

  @override
  void initState() {
    super.initState();
    final base = widget.base;
    _name = TextEditingController(text: base?.name ?? '');
    _fields = base == null
        ? [_FieldDraft(label: '', type: FieldType.text)]
        : [
            for (final f in base.fields)
              _FieldDraft(label: f.label, type: f.type, originalKey: f.key),
          ];
  }

  @override
  void dispose() {
    _name.dispose();
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  /// 生成稳定的字段 key。
  ///
  /// 老字段沿用原 key（这样编辑已有模板时，卡片里同名字段的内容不会丢）；
  /// 新字段用 fieldN，保证不与既有 key 撞。
  String _keyFor(int index) {
    final draft = _fields[index];
    if (draft.originalKey != null) return draft.originalKey!;
    final used = {
      for (var i = 0; i < _fields.length; i++)
        if (i != index && _fields[i].originalKey != null)
          _fields[i].originalKey!,
    };
    var n = index + 1;
    while (used.contains('field$n')) {
      n++;
    }
    return 'field$n';
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('模板名不能为空')));
      return;
    }
    final fields = <TemplateField>[];
    for (var i = 0; i < _fields.length; i++) {
      final label = _fields[i].label.text.trim();
      // 空名字段**不能静默丢掉**：用户在界面上加了这一行，
      // 保存后它凭空消失，等于「我加的东西没了」。真机就踩到过：
      // 加了图片字段但名字没填，保存后模板里只剩两个字段。
      if (label.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('字段 ${i + 1} 还没填名字')),
        );
        return;
      }
      fields.add(
        TemplateField(key: _keyFor(i), label: label, type: _fields[i].type),
      );
    }
    if (fields.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('至少加一个字段')));
      return;
    }
    Navigator.pop(
      context,
      CardTemplate(
        id: widget.base?.id ?? 0,
        name: name,
        fields: fields,
        builtin: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return AlertDialog(
      title: Text(widget.base == null ? '新建模板' : '编辑模板'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: '模板名',
                  hintText: '例：单词卡',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '字段（顺序即渲染顺序）',
                style: TextStyle(fontSize: 12, color: t.colors.text2),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _fields.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _fields[i].label,
                          decoration: InputDecoration(
                            labelText: '字段 ${i + 1}',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // 类型选择：v3.1.0 只有 text 真正可用。
                      DropdownButton<FieldType>(
                        value: _fields[i].type,
                        items: [
                          for (final type in FieldType.values)
                            DropdownMenuItem(
                              value: type,
                              child: Text(
                                type.label,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          // v3.1.1：image 已可用；audio 要等 v3.2。
                          if (value == FieldType.audio) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('音频字段将在 v3.2 开放'),
                              ),
                            );
                            return;
                          }
                          setState(() => _fields[i].type = value);
                        },
                      ),
                      IconButton(
                        tooltip: '删除字段',
                        onPressed: _fields.length <= 1
                            ? null
                            : () => setState(() {
                                _fields.removeAt(i).dispose();
                              }),
                        icon: const Icon(Icons.close, size: 16),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                onPressed: () => setState(
                  () =>
                      _fields.add(_FieldDraft(label: '', type: FieldType.text)),
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('加一个字段', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

class _FieldDraft {
  _FieldDraft({required String label, required this.type, this.originalKey})
    : label = TextEditingController(text: label);

  final TextEditingController label;
  FieldType type;
  final String? originalKey;

  void dispose() => label.dispose();
}
