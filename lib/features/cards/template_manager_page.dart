import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'template_editor_dialog.dart';
import 'templates.dart';

/// /templates —— 模板管理（v3.1 契约 §2.9）。
///
/// 入口固定在编辑器的「管理模板」。
/// 内置三个**只读**，只能「以此为模板新建」；自定义可改可删。
class TemplateManagerPage extends ConsumerStatefulWidget {
  const TemplateManagerPage({super.key});

  @override
  ConsumerState<TemplateManagerPage> createState() =>
      _TemplateManagerPageState();
}

class _TemplateManagerPageState extends ConsumerState<TemplateManagerPage> {
  List<CardTemplate> _templates = const [];
  Map<String, int> _usage = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = ref.read(templateStoreProvider);
    final repo = ref.read(cardRepositoryProvider);
    final templates = await store.load();
    final usage = <String, int>{};
    for (final t in templates) {
      if (t.builtin) continue;
      usage[t.name] = await repo.countCardsUsingTemplate(t.name);
    }
    if (!mounted) return;
    setState(() {
      _templates = templates;
      _usage = usage;
      _loading = false;
    });
  }

  /// [base] 是对话框里预填的原型；[asNew] 决定保存到哪。
  ///
  /// 「以此为模板新建」会带 base（预填字段）但必须**新建**：
  /// 之前用 `base == null` 判断，复制时传的是 `id: 0`，
  /// 于是走 update → `模板不存在` 异常被异步回调吞掉 →
  /// 对话框关了、提示也没有、库里什么都没写。真机就是这么踩到的。
  Future<void> _createOrEdit({
    CardTemplate? base,
    bool asNew = false,
    bool dedupeName = false,
  }) async {
    final result = await showDialog<CardTemplate>(
      context: context,
      builder: (_) => TemplateEditorDialog(base: base),
    );
    if (result == null) return;
    final store = ref.read(templateStoreProvider);
    final creating = base == null || asNew;
    try {
      if (creating) {
        // v3.10：名字必须唯一——卡片快照靠名字回指模板，同名会互相串
        // （各 1 张卡的两个模板都显示「2 张在用」，删一个会被另一个挡住）。
        //
        // 这里是**总闸**，不管从哪条路进来（新建 / 以此为模板新建 / 复制）
        // 都要过一遍；复制场景原本硬编码 `'${name} 副本'`，连点两次就重名。
        final name = await store.uniqueName(result.name);
        await store.create(name: name, fields: result.fields);
      } else {
        // 重命名也要查重（excludeId: 自己正在用的名字不算占用）。
        final name = await store.uniqueName(result.name, excludeId: base.id);
        await store.update(result.copyWith(id: base.id, name: name));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('保存模板失败：$e')));
      return;
    }
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(creating ? '模板已创建' : '模板已更新')));
  }

  Future<void> _delete(CardTemplate t) async {
    final inUse = _usage[t.name] ?? 0;
    if (inUse > 0) {
      // 契约 §2.9：有卡在用则**拒绝**，不是「确认后强删」。
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('删不掉'),
          content: Text('还有 $inUse 张卡在用这个模板。先把它们改成别的模板，再来删。'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除模板「${t.name}」？'),
        content: const Text('模板删掉后不能恢复。已有的卡不受影响（它们各自存了快照）。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(templateStoreProvider).delete(t.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              children: [
                const PageHeader(
                  title: '模板管理',
                  subtitle: '内置模板只读；自定义可改可删',
                  showBack: true,
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : ContentWidth(
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            children: [
                              for (final template in _templates)
                                _TemplateRow(
                                  template: template,
                                  usage: _usage[template.name] ?? 0,
                                  onEdit: template.builtin
                                      ? null
                                      : () => _createOrEdit(base: template),
                                  onDuplicate: () => _createOrEdit(
                                    asNew: true,
                                    base: template.copyWith(
                                      id: 0,
                                      name: '${template.name} 副本',
                                      builtin: false,
                                      builtinModel: null,
                                    ),
                                    // 名字唯一化交给 _createOrEdit（它是异步的，
                                    // 要读库才知道有哪些名字被占了）。
                                    dedupeName: true,
                                  ),
                                  onDelete: template.builtin
                                      ? null
                                      : () => _delete(template),
                                ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => _createOrEdit(),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('新建模板'),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateRow extends StatelessWidget {
  const _TemplateRow({
    required this.template,
    required this.usage,
    this.onEdit,
    required this.onDuplicate,
    this.onDelete,
  });

  final CardTemplate template;
  final int usage;
  final VoidCallback? onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    template.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (template.builtin)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: t.colors.surface2,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: t.colors.border),
                    ),
                    child: Text(
                      '内置',
                      style: TextStyle(fontSize: 10, color: t.colors.text3),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${template.fields.length} 个字段'
              '${template.builtin ? '' : ' · $usage 张卡在用'}',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final f in template.fields)
                  Chip(
                    label: Text(f.label, style: const TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (onEdit != null)
                  TextButton(
                    onPressed: onEdit,
                    child: const Text('编辑', style: TextStyle(fontSize: 12)),
                  ),
                TextButton(
                  onPressed: onDuplicate,
                  child: const Text('以此为模板新建', style: TextStyle(fontSize: 12)),
                ),
                if (onDelete != null)
                  TextButton(
                    onPressed: onDelete,
                    child: Text(
                      '删除',
                      style: TextStyle(fontSize: 12, color: t.colors.danger),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
