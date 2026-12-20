import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_card_parser.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// /ai/from-text —— 从文本生成卡（契约 §3.5 四宫格第三格）。
///
/// 之前这一格点下去只是开个空会话，没有粘贴入口。这里给它真实落地：
/// 粘贴笔记 → 本地按 `Q:/A:` 解析 → 逐条预览 → 批量存为**草稿**。
///
/// 硬规则不变：AI 与粘贴都只产草稿，入库仍需在草稿审阅页确认。
class AiFromTextPage extends ConsumerStatefulWidget {
  const AiFromTextPage({super.key});

  @override
  ConsumerState<AiFromTextPage> createState() => _AiFromTextPageState();
}

class _AiFromTextPageState extends ConsumerState<AiFromTextPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  ParsedCards _parsed = const ParsedCards(cards: [], skipped: 0);
  final Set<int> _selected = {};
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _parse() {
    final result = parseCardsFromText(_input.text);
    setState(() {
      _parsed = result;
      // 默认全选：解析出来的就是用户想存的内容。
      _selected
        ..clear()
        ..addAll(List.generate(result.length, (i) => i));
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      _toast('剪贴板是空的');
      return;
    }
    _input.text = text;
    _parse();
    _toast('已粘贴并解析');
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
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
                PageHeader(
                  title: '从文本生成卡',
                  subtitle: '粘贴笔记，按 Q:/A: 拆成卡片草稿',
                  actions: [
                    TextButton.icon(
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.content_paste, size: 16),
                      label: const Text('粘贴', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
                Expanded(
                  child: ContentWidth(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: [
                        _inputCard(t),
                        const SizedBox(height: 12),
                        _resultHeader(t),
                        const SizedBox(height: 8),
                        ..._previewList(t),
                      ],
                    ),
                  ),
                ),
                _actionBar(t),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputCard(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NativeTextField(
            controller: _input,
            minLines: 6,
            maxLines: 12,
            style: const TextStyle(fontSize: 13, height: 1.6),
            decoration: const InputDecoration(
              hintText: '把笔记粘在这里。每张卡用 Q: 和 A: 起头，例如\n\nQ: 什么是线粒体？\nA: 细胞的供能细胞器',
              hintMaxLines: 4,
              border: InputBorder.none,
              isDense: true,
            ),
            onChanged: (_) {
              // 边打字边解析，省掉一次「解析」点击。
              _parse();
            },
          ),
          const SizedBox(height: 8),
          // 提示文字 + 清空按钮：窄屏会溢出 42px（真机抓到），
          // 改成文字占满剩余宽度并允许换行，按钮固定在一侧。
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '支持 Q:/A:、问：/答：、带编号或 - 前缀、**加粗** 标记',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: t.colors.hint,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  _input.clear();
                  setState(() {
                    _parsed = const ParsedCards(cards: [], skipped: 0);
                    _selected.clear();
                  });
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('清空', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _resultHeader(PaperTheme t) {
    final n = _parsed.length;
    return Row(
      children: [
        Text(
          n == 0 ? '还没解析出卡片' : '解析出 $n 张卡',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.colors.text2,
          ),
        ),
        if (_parsed.skipped > 0) ...[
          const SizedBox(width: 8),
          Text(
            '· ${_parsed.skipped} 张缺答案已跳过',
            style: TextStyle(fontSize: 11, color: t.colors.warning),
          ),
        ],
        const Spacer(),
        if (n > 0)
          TextButton(
            onPressed: () => setState(() {
              if (_selected.length == n) {
                _selected.clear();
              } else {
                _selected
                  ..clear()
                  ..addAll(List.generate(n, (i) => i));
              }
            }),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              _selected.length == n ? '全不选' : '全选',
              style: const TextStyle(fontSize: 12),
            ),
          ),
      ],
    );
  }

  List<Widget> _previewList(PaperTheme t) {
    if (_parsed.length == 0) {
      return [
        PaperCard(
          child: Text(
            '粘贴带 Q:/A: 标记的文本后，这里会逐条预览，确认后再存为草稿。',
            style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.hint),
          ),
        ),
      ];
    }
    return [
      for (var i = 0; i < _parsed.length; i++) ...[
        if (i > 0) const SizedBox(height: 8),
        _previewTile(t, i, _parsed.cards[i]),
      ],
    ];
  }

  Widget _previewTile(PaperTheme t, int index, ParsedCard card) {
    final selected = _selected.contains(index);
    return PaperCard(
      padding: const EdgeInsets.all(14),
      color: selected ? t.colors.accentSoft : null,
      onTap: () => setState(() {
        if (!_selected.remove(index)) _selected.add(index);
      }),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                size: 18,
                color: selected ? t.colors.accentStrong : t.colors.text3,
              ),
              const SizedBox(width: 8),
              Text(
                '第 ${index + 1} 张',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            card.front,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            card.back,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, height: 1.6, color: t.colors.text3),
          ),
        ],
      ),
    );
  }

  Widget _actionBar(PaperTheme t) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => context.pop(),
              child: const Text('返回'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: (_busy || _selected.isEmpty) ? null : _saveAsDrafts,
              child: Text('存为草稿（${_selected.length}）'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAsDrafts() async {
    setState(() => _busy = true);
    final repo = ref.read(aiRepositoryProvider);
    final deckId = ref.read(currentDeckProvider)?.id;
    var saved = 0;
    for (final index in _selected.toList()..sort()) {
      final card = _parsed.cards[index];
      await repo.addDraft(front: card.front, back: card.back, deckId: deckId);
      saved++;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selected.clear();
    });
    // 硬规则：只进草稿箱，用户在草稿审阅页确认后才入库。
    context.push('/ai/drafts');
    _toast('已存 $saved 张草稿，去草稿箱确认入库');
  }
}

/// 供四宫格调用：进入粘贴页。
Future<void> openFromTextPage(BuildContext context) async {
  await context.push('/ai/from-text');
}
