import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'templates.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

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
        ? [_newDraft(label: '')]
        : [
            for (final f in base.fields)
              _FieldDraft(
                label: f.label,
                type: f.type,
                draftKey: f.key,
                originalKey: f.key,
              ),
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

  /// 新字段的草稿：key 在这里**当场定下**，此后跟着这一行走。
  ///
  /// 老字段沿用原 key（编辑已有模板时，卡片里同名字段的内容不会丢）；
  /// 新字段用没被占用的 fieldN。
  ///
  /// v3.6 为什么要提前定 key：契约 §2.9 要求字段可排序。若 key 仍按行号
  /// 现算，把第 1 行拖到第 2 行后两行的 key 就互换了——那等于把卡片里
  /// 两个字段的内容对调，比不能排序还糟。
  /// 传 existing 而不是读 _fields：initState 里 _fields 还没赋值，
  /// 直接读 late 字段会抛 LateInitializationError。
  static _FieldDraft _newDraft({
    required String label,
    FieldType? type,
    List<_FieldDraft> existing = const [],
  }) {
    final used = {for (final f in existing) f.draftKey};
    var n = existing.length + 1;
    while (used.contains('field$n')) {
      n++;
    }
    return _FieldDraft(
      label: label,
      type: type ?? FieldType.text,
      draftKey: 'field$n',
    );
  }

  /// 拖拽重排：只交换草稿位置，不动每个草稿自己绑的 key。
  void _reorder(int from, int to) {
    if (from == to) return;
    setState(() {
      final moved = _fields.removeAt(from);
      _fields.insert(to, moved);
    });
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
        TemplateField(
          key: _fields[i].draftKey,
          label: label,
          type: _fields[i].type,
        ),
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
              NativeTextField(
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
              // 契约 §2.9「字段可增删、**可排序**」：拖左侧把手上下移动。
              // 用 ReorderableListView 而不是自己算拖拽坐标——它已经处理了
              // 长按启动、自动滚动与动画，自己写只会少几个边界情况。
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _fields.length,
                // onReorderItem 的 newIndex 已经按「摘掉旧位置」修正过，
                // 不用再 to > from ? to - 1 : to 那套老算术。
                onReorderItem: _reorder,
                itemBuilder: (context, i) {
                  final draft = _fields[i];
                  return Padding(
                    key: ValueKey(draft.draftKey),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: Semantics(
                            label: '拖动字段 ${i + 1} 调整顺序',
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
                              child: Icon(
                                Icons.drag_indicator,
                                size: 18,
                                color: t.colors.hint,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: NativeTextField(
                            controller: draft.label,
                            decoration: InputDecoration(
                              labelText: '字段 ${i + 1}',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // 类型选择：v3.1.0 只有 text 真正可用。
                        DropdownButton<FieldType>(
                          value: draft.type,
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
                            // v3.2：三种类型都可选了。
                            // 注意 audio 契约写的是「只在导入时自动带」——
                            // 手动建模板允许选，但编辑器里不给录音入口，
                            // 只能像图片一样从文件里挑已有音频。
                            setState(() => draft.type = value);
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
                  );
                },
              ),
              TextButton.icon(
                onPressed: () => setState(
                  () => _fields.add(_newDraft(label: '', existing: _fields)),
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
  _FieldDraft({
    required String label,
    required this.type,
    required this.draftKey,
    this.originalKey,
  }) : label = TextEditingController(text: label);

  final TextEditingController label;
  FieldType type;

  /// 这一行写进 fields_json 的 key。跟行走、不跟行号走。
  final String draftKey;

  /// 编辑已有模板时的原始 key（为空表示这是新加的行）。
  final String? originalKey;

  void dispose() => label.dispose();
}
