import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../ai/ai_entry.dart';
import '../decks/models.dart';
import '../review/fsrs.dart';
import 'card_fields_view.dart';
import 'models.dart';

class CardDetailPage extends ConsumerStatefulWidget {
  const CardDetailPage({super.key, required this.cardId});

  final int cardId;

  @override
  ConsumerState<CardDetailPage> createState() => _CardDetailPageState();
}

class _CardDetailPageState extends ConsumerState<CardDetailPage> {
  CardItem? _card;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final card = await ref.read(cardRepositoryProvider).findCard(widget.cardId);
    if (!mounted) return;
    setState(() {
      _card = card;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final card = _card;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: '卡片详情',
                  showBack: true,
                  actions: [
                    IconButton(
                      tooltip: AppStrings.historyTitle,
                      visualDensity: VisualDensity.compact,
                      onPressed: card == null
                          ? null
                          : () => context.push('/card/${card.id}/history'),
                      icon: const Icon(Icons.history),
                    ),
                    IconButton(
                      tooltip: '移动到科目',
                      visualDensity: VisualDensity.compact,
                      onPressed: card == null ? null : () => _move(card),
                      icon: const Icon(Icons.drive_file_move_outlined),
                    ),
                    IconButton(
                      tooltip: '编辑',
                      visualDensity: VisualDensity.compact,
                      onPressed: card == null
                          ? null
                          : () async {
                              await context.push('/editor?cardId=${card.id}');
                              _load();
                            },
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: '删除',
                      visualDensity: VisualDensity.compact,
                      onPressed: card == null ? null : () => _delete(card),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : card == null
                      ? const EmptyState(title: '卡片不存在或已删除')
                      : ListView(
                          padding: contentPadding(context, bottom: 32),
                          children: [
                            PaperCard(
                              elevated: true,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (card.modelType ==
                                      NoteModelType.choice) ...[
                                    Text(
                                      '题干',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: t.colors.hint,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      card.choiceQuestion,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        height: 1.6,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    for (
                                      var i = 0;
                                      i < card.choiceOptions.length;
                                      i++
                                    )
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Icon(
                                              i == card.choiceAnswer
                                                  ? Icons.check_circle
                                                  : Icons
                                                        .radio_button_unchecked,
                                              size: 16,
                                              color: i == card.choiceAnswer
                                                  ? t.colors.success
                                                  : t.colors.hint,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                '${String.fromCharCode(65 + i)}. ${card.choiceOptions[i]}',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  height: 1.6,
                                                  fontWeight:
                                                      i == card.choiceAnswer
                                                      ? FontWeight.w600
                                                      : FontWeight.normal,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ] else ...[
                                    Text(
                                      card.modelType == NoteModelType.cloze
                                          ? '正面（隐藏当前空）'
                                          : '正面',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: t.colors.hint,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    CardFieldsView(
                                      card: card,
                                      showAnswer: false,
                                      store: ref.read(mediaStoreProvider),
                                      showFieldLabels:
                                          card.templateSnapshot != null,
                                      textStyle: const TextStyle(
                                        fontSize: 20,
                                        height: 1.6,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Divider(color: t.colors.border),
                                    const SizedBox(height: 16),
                                    Text(
                                      '背面',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: t.colors.hint,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    CardFieldsView(
                                      card: card,
                                      showAnswer: true,
                                      store: ref.read(mediaStoreProvider),
                                      showFieldLabels:
                                          card.templateSnapshot != null,
                                      textStyle: TextStyle(
                                        fontSize: 16,
                                        height: 1.8,
                                        color: t.colors.text2,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            PaperCard(
                              child: Column(
                                children: [
                                  _Row(
                                    '类型',
                                    card.modelType == NoteModelType.cloze
                                        ? '${card.modelType.label} · 第 ${card.ord} 空'
                                        : card.modelType.label,
                                  ),
                                  _Row('状态', card.state.label),
                                  _Row(
                                    '到期',
                                    relativeDayLabel(card.due, DateTime.now()),
                                  ),
                                  _Row(
                                    '稳定度 S',
                                    card.stability.toStringAsFixed(4),
                                  ),
                                  _Row(
                                    '难度 D',
                                    card.difficulty.toStringAsFixed(4),
                                  ),
                                  _Row('复习次数', '${card.reps}'),
                                  _Row('遗忘次数', '${card.lapses}'),
                                  _Row(
                                    '可提取性',
                                    '${(card.retrievability * 100).toStringAsFixed(1)}%',
                                  ),
                                  _Row(
                                    '标签',
                                    card.tags.isEmpty
                                        ? '—'
                                        : card.tags.join('、'),
                                  ),
                                  _Row('埋藏', card.isBuried ? '已埋到明天' : '—'),
                                  _Row(
                                    'leech',
                                    card.leech
                                        ? (card.suspended ? '已标记并挂起' : '已标记')
                                        : '—',
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => card.isBuried
                                              ? _unbury(card)
                                              : _bury(card),
                                          icon: const Icon(
                                            Icons.bedtime_outlined,
                                            size: 16,
                                          ),
                                          label: Text(
                                            card.isBuried ? '解除埋藏' : '埋到明天',
                                          ),
                                        ),
                                      ),
                                      if (card.leech) ...[
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () => _clearLeech(card),
                                            icon: const Icon(
                                              Icons.restart_alt,
                                              size: 16,
                                            ),
                                            label: const Text('清除 leech'),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            // 契约 §2.4「新增 AI 区」：解释 / 相似 / 简化，
                            // 一律产出草稿，入库前由用户确认。
                            PaperCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_outlined,
                                        size: 18,
                                        color: t.colors.accentStrong,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '问 AI',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: t.colors.text2,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final ask in const [
                                        AiAskKind.explain,
                                        AiAskKind.similar,
                                        AiAskKind.simplify,
                                      ])
                                        OutlinedButton.icon(
                                          onPressed: () => _askAi(card, ask),
                                          icon: const Icon(
                                            Icons.chat_bubble_outline,
                                            size: 16,
                                          ),
                                          label: Text(ask.label),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'AI 只产出草稿，入库前由你确认。',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: t.colors.hint,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            PaperCard(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.calculate_outlined,
                                    size: 18,
                                    color: t.colors.hint,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '下一间隔（按当前 S 与目标记忆率）：${dayIntervalLabel(FsrsV6Engine(ref.read(currentDeckProvider)?.config ?? DeckConfig.defaults).intervalFor(card.stability))}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: t.colors.hint,
                                        height: 1.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 带这张卡去 AI 会话（提示词已按能力入口预填）。
  Future<void> _askAi(CardItem card, AiAskKind ask) async {
    await startAiSessionWithCards(context, ref, cardIds: [card.id], ask: ask);
  }

  Future<void> _bury(CardItem card) async {
    await ref.read(cardRepositoryProvider).buryNote(noteId: card.noteId);
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已埋到明天')));
    await _load();
  }

  Future<void> _unbury(CardItem card) async {
    await ref.read(cardRepositoryProvider).unburyNote(noteId: card.noteId);
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已解除埋藏')));
    await _load();
  }

  Future<void> _clearLeech(CardItem card) async {
    await ref.read(cardRepositoryProvider).clearLeech(card.id);
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已取消挂起并清除 leech')));
    await _load();
  }

  Future<void> _move(CardItem card) async {
    final decks = ref.read(decksProvider).valueOrNull ?? const <Deck>[];
    final others = decks.where((deck) => deck.id != card.deckId).toList();
    if (others.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('没有其它科目可移动')));
      return;
    }
    final selected = await showModalBottomSheet<Deck>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '移动到科目',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            for (final deck in others)
              ListTile(
                dense: true,
                title: Text(deck.name),
                onTap: () => Navigator.pop(context, deck),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (selected == null) return;
    try {
      final moved = await ref
          .read(cardRepositoryProvider)
          .moveNote(noteId: card.noteId, newDeckId: selected.id);
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已移动到「${selected.name}」，共 $moved 张卡片')),
      );
      context.go('/library');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(CardItem card) async {
    final isCloze = card.modelType == NoteModelType.cloze;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isCloze ? '删除这条填空笔记？' : '删除这张卡片？'),
        content: Text(
          isCloze ? '这条笔记派生的所有填空卡片都会进入回收站，复习日志保留。' : '卡片会被软删除，复习日志保留。',
        ),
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
    if (confirmed != true) return;
    await ref.read(cardRepositoryProvider).softDeleteCard(card.id);
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    context.pop();
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
