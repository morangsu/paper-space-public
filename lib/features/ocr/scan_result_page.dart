import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ocr_result.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// 识别结果（v3.4 契约 §2.16）。
///
/// 上：原图（可缩放）；下：文本块列表，每块可勾选、可就地编辑；
/// 低置信度黄底 +「可能不准」；每块右侧「→ 填入正面 / 背面」，
/// 底部「用选中的建卡」。
class ScanResultPage extends ConsumerStatefulWidget {
  const ScanResultPage({
    super.key,
    required this.imagePath,
    required this.result,
  });

  final String imagePath;
  final OcrResult result;

  @override
  ConsumerState<ScanResultPage> createState() => _ScanResultPageState();
}

class _ScanResultPageState extends ConsumerState<ScanResultPage> {
  late List<OcrBlock> _blocks;
  late final List<bool> _selected;
  late final List<TextEditingController> _controllers;
  /// 窄屏下图片区是否展开。编辑文本时键盘弹出会自动收起，让编辑区拿到整屏；
  /// 收起后仍可点「图片」重新展开（或点缩略图全屏放大对照纸质）。
  bool _imageExpanded = true;

  @override
  void initState() {
    super.initState();
    _blocks = widget.result.blocks;
    // 默认全选：扫描的意图就是「这几行我都要」。个别不要的自己取消。
    _selected = [for (final _ in _blocks) true];
    _controllers = [
      for (final block in _blocks) TextEditingController(text: block.text),
    ];
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  List<String> get _selectedTexts => [
    for (var i = 0; i < _blocks.length; i++)
      if (_selected[i]) _controllers[i].text.trim(),
  ]..removeWhere((text) => text.isEmpty);

  /// 契约 §2.16 的四个状态在这里给用户看一句人话。
  String get _statusLine => switch (widget.result.outcome) {
    OcrOutcome.success => '识别到 ${_blocks.length} 段文字',
    OcrOutcome.partial => '识别到 ${_blocks.length} 段，但都不太确定，建议核对',
    OcrOutcome.noText => '没有发现文字：换个角度或调亮一点再拍一张',
    OcrOutcome.failed => widget.result.error ?? '识别失败',
  };

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              children: [
                PageHeader(
                  title: '识别结果',
                  subtitle: _statusLine,
                  showBack: true,
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // 契约「上原图、下文本块」；宽屏改左右分栏，屏幕不浪费。
                      final wide = constraints.maxWidth >= 720;
                      if (wide) {
                        final image = _imagePane(t);
                        final list = _blockPane(t);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: image),
                            Container(width: 1, color: t.colors.border),
                            Expanded(child: list),
                          ],
                        );
                      }
                      // 窄屏：图片与文本块进同一个滚动视图。
                      // 键盘弹出时图片自动收起：编辑条目时用户是在改文字，
                      // 不需要图片占掉四成高度；收起后编辑区可以用满剩余空间。
                      // 图片与文本块放在同一个滚动视图里：用户往下看条目时
                      // 图片会跟随滚出视口，而不是固定占着顶部一块、让编辑区
                      // 只剩一小截（真机上用户反馈的问题）。
                      final showImage = _imageExpanded && !keyboardOpen;
                      final image = _imagePane(t);
                      final list = _blockPane(t);
                      return CustomScrollView(
                        key: const ValueKey('scan-result-scroll'),
                        slivers: [
                          if (showImage)
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height: (constraints.maxHeight * 0.3)
                                    .clamp(120.0, 260.0),
                                child: image,
                              ),
                            )
                          else
                            SliverToBoxAdapter(
                              child: _imageToggleBar(t, expanded: false),
                            ),
                          if (_blocks.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: list,
                            )
                          else
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                              sliver: SliverList.builder(
                                itemCount: _blocks.length,
                                itemBuilder: (context, index) =>
                                    _blockCard(t, index),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                _bottomBar(t),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _imagePane(PaperTheme t) {
    // 契约：原图可缩放。没有 InteractiveViewer 的话，密密麻麻的
    // 试卷图根本没法核对某一行识别得对不对。
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      decoration: BoxDecoration(
        color: t.colors.progress,
        borderRadius: BorderRadius.circular(t.radii.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 点缩略图 → 全屏查看，可双指缩放；小屏上缩略图太小，
          // 对照纸质材料时经常需要放大看某一行。
          GestureDetector(
            key: const ValueKey('scan-image-open'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _openImageViewer(t),
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 6,
              child: Image.file(
                File(widget.imagePath),
                fit: BoxFit.contain,
                width: double.infinity,
                errorBuilder: (context, error, stack) => Center(
                  child: Text(
                    '原图加载失败',
                    style: TextStyle(fontSize: 12, color: t.colors.hint),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 6,
            bottom: 6,
            child: _imageOverlayButton(
              t,
              icon: Icons.zoom_in,
              tooltip: '放大图片',
              onTap: () => _openImageViewer(t),
            ),
          ),
          Positioned(
            right: 6,
            top: 6,
            child: _imageOverlayButton(
              t,
              icon: Icons.expand_less,
              tooltip: '收起图片',
              onTap: () => setState(() => _imageExpanded = false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _imageToggleBar(PaperTheme t, {required bool expanded}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Row(
        children: [
          TextButton.icon(
            key: const ValueKey('scan-image-toggle'),
            onPressed: () => setState(() => _imageExpanded = !expanded),
            icon: Icon(
              expanded ? Icons.expand_less : Icons.image_outlined,
              size: 18,
            ),
            label: Text(expanded ? '收起图片' : '展开图片'),
          ),
          const Spacer(),
          if (!expanded)
            Text(
              '点缩略图可全屏放大',
              style: TextStyle(fontSize: 10, color: t.colors.hint),
            ),
        ],
      ),
    );
  }

  Widget _imageOverlayButton(
    PaperTheme t, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        padding: EdgeInsets.zero,
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: Colors.white),
      ),
    );
  }

  Future<void> _openImageViewer(PaperTheme t) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 8,
                child: Center(
                  child: Image.file(
                    File(widget.imagePath),
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) => const Center(
                      child: Text(
                        '原图加载失败',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: '关闭图片',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blockPane(PaperTheme t) {
    if (_blocks.isEmpty) {
      return EmptyState(
        icon: Icons.text_snippet_outlined,
        title: widget.result.outcome == OcrOutcome.failed ? '识别失败' : '没有文字',
        hint: widget.result.outcome == OcrOutcome.failed
            ? '可以回上一页重拍，或换个角度再试。'
            : '太暗、反光、过于模糊的图都识别不出文字。',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      itemCount: _blocks.length,
      itemBuilder: (context, index) => _blockCard(t, index),
    );
  }

  Widget _blockCard(PaperTheme t, int index) {
    final block = _blocks[index];
    final low = block.lowConfidence;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      decoration: BoxDecoration(
        // 契约：低置信度黄底。用主题 warning 的浅色，深色主题下也看得见。
        color: low ? t.colors.warning.withValues(alpha: 0.12) : t.colors.surface,
        borderRadius: BorderRadius.circular(t.radii.md),
        border: Border.all(
          color: _selected[index] ? t.colors.accent : t.colors.border,
          width: _selected[index] ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Checkbox(
                value: _selected[index],
                onChanged: (value) =>
                    setState(() => _selected[index] = value ?? false),
              ),
              Expanded(
                child: NativeTextField(
                  controller: _controllers[index],
                  // 契约「点文本块可就地编辑」：直接可写，别再套一层入口。
                  maxLines: null,
                  style: const TextStyle(fontSize: 13, height: 1.5),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${(block.confidence * 100).round()}%',
                    style: TextStyle(
                      fontSize: 10,
                      color: low ? t.colors.warning : t.colors.hint,
                    ),
                  ),
                  if (low)
                    Text(
                      '可能不准',
                      style: TextStyle(fontSize: 9, color: t.colors.warning),
                    ),
                ],
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _fill(index, front: true),
                icon: const Icon(Icons.arrow_upward, size: 14),
                label: const Text('填入正面', style: TextStyle(fontSize: 11)),
              ),
              TextButton.icon(
                onPressed: () => _fill(index, front: false),
                icon: const Icon(Icons.arrow_downward, size: 14),
                label: const Text('填入背面', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 「→ 填入正面 / 背面」：直接把这段文字带进编辑器并预填。
  ///
  /// 编辑器目前只收 cardId，所以借 query 传正文——比引入一份全局
  /// 预填状态轻，而且用户从编辑器返回后不会残留上一次的文本。
  Future<void> _fill(int index, {required bool front}) async {
    final text = _controllers[index].text.trim();
    if (text.isEmpty) return;
    final query = Uri(
      queryParameters: {if (front) 'front': text else 'back': text},
    ).query;
    await context.push('/editor?$query');
  }

  Future<void> _createFromSelected() async {
    final texts = _selectedTexts;
    if (texts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先勾选要用的文字')),
      );
      return;
    }
    // 两段以上：第一段做正面、其余拼背面；只有一段时背面留空。
    final front = texts.first;
    final back = texts.length > 1 ? texts.skip(1).join('\n') : '';
    final query = Uri(
      queryParameters: {'front': front, if (back.isNotEmpty) 'back': back},
    ).query;
    await context.push('/editor?$query');
  }

  Widget _bottomBar(PaperTheme t) {
    final count = _selected.where((v) => v).length;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        // 键盘高度由 Scaffold 的 resizeToAvoidBottomInset 处理；
        // 这里再加一次 viewInsets 会把底栏顶到键盘上方再垫一层空白
        // （真机截图里就是编辑时中间那一大段空白的来源）。
        12,
      ),
      child: Row(
        children: [
          Text(
            '已选 $count / ${_blocks.length}',
            style: TextStyle(fontSize: 12, color: t.colors.hint),
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: _blocks.isEmpty ? null : _createFromSelected,
            icon: const Icon(Icons.add_card, size: 18),
            label: const Text('用选中的建卡'),
          ),
        ],
      ),
    );
  }
}
