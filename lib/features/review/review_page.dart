import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../ai/ai_entry.dart';
import '../cards/cloze.dart';
import '../cards/card_fields_view.dart';
import '../cards/cloze_view.dart';
import '../cards/models.dart';
import '../decks/models.dart';
import 'fsrs.dart';
import 'mix_entry.dart';
import 'review_repository.dart';

class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key});

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  SessionStart? _session;
  List<CardItem> _cards = const [];
  int _index = 0;
  bool _showAnswer = false;
  int? _selectedOption;
  bool _loading = true;
  String? _error;
  DateTime _shownAt = DateTime.now().toUtc();
  Timer? _leaseTimer;

  bool _autoKick = false;

  /// 卡型筛选（契约 §7.2）：null = 不限，跟随队列原顺序。
  NoteModelType? _typeFilter;

  /// 当前卡型筛选后的可见队列。
  List<CardItem> get _queue => _typeFilter == null
      ? _cards
      : _cards.where((c) => c.modelType == _typeFilter).toList(growable: false);

  @override
  void initState() {
    super.initState();
    // 首次渲染时 decksProvider 可能仍在加载，等 build 拿到科目后再取卡（见 build 里的 _autoKick）。
  }

  @override
  void dispose() {
    _leaseTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    if (ref.read(restoreGateProvider)) {
      setState(() {
        _loading = false;
        _error = '正在恢复数据，恢复完成后即可继续复习。';
      });
      return;
    }
    final deck = ref.read(currentDeckProvider);
    if (deck == null) {
      setState(() {
        _loading = false;
        _cards = const [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = DateTime.now().toUtc();
      final repo = ref.read(reviewRepositoryProvider);
      await repo.expireStaleSessions(now: now);
      final session = await repo.startSession(deckId: deck.id, now: now);
      final cards = <CardItem>[];
      if (session != null) {
        for (final id in session.cardIds) {
          final card = await ref.read(cardRepositoryProvider).findCard(id);
          if (card != null) cards.add(card);
        }
      }
      if (!mounted) return;
      setState(() {
        _session = session;
        _cards = cards;
        _index = 0;
        _showAnswer = false;
        _selectedOption = null;
        _loading = false;
        _shownAt = DateTime.now().toUtc();
      });
      if (session != null) {
        _leaseTimer?.cancel();
        _leaseTimer = Timer.periodic(
          const Duration(seconds: 30),
          (_) => repo.renewLease(
            sessionId: session.sessionId,
            now: DateTime.now().toUtc(),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _grade(Grade grade) async {
    final session = _session;
    final queue = _queue;
    if (session == null || _index >= queue.length) return;
    final card = queue[_index];
    final at = DateTime.now().toUtc();
    final elapsedMs = at.difference(_shownAt).inMilliseconds;
    try {
      await ref
          .read(reviewRepositoryProvider)
          .submitReview(
            sessionId: session.sessionId,
            cardId: card.id,
            grade: grade,
            at: at,
            elapsedMs: elapsedMs,
          );
      if (!mounted) return;
      setState(() {
        _index += 1;
        _showAnswer = false;
        _selectedOption = null;
        _shownAt = DateTime.now().toUtc();
      });
      if (_index >= queue.length) {
        _leaseTimer?.cancel();
        await ref
            .read(reviewRepositoryProvider)
            .finishSession(
              sessionId: session.sessionId,
              now: DateTime.now().toUtc(),
            );
        if (!mounted) return;
        context.go('/session');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// V1.1：把当前卡所在笔记埋到明天并跳过本卡（不写复习日志、不消耗名额）。
  Future<void> _buryCurrent() async {
    final session = _session;
    final queue = _queue;
    if (session == null || _index >= queue.length) return;
    final card = queue[_index];
    await ref.read(cardRepositoryProvider).buryNote(noteId: card.noteId);
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已埋到明天')));
    setState(() {
      _index += 1;
      _showAnswer = false;
      _selectedOption = null;
      _shownAt = DateTime.now().toUtc();
    });
    if (_index >= queue.length) {
      _leaseTimer?.cancel();
      await ref
          .read(reviewRepositoryProvider)
          .finishSession(
            sessionId: session.sessionId,
            now: DateTime.now().toUtc(),
          );
      if (!mounted) return;
      context.go('/session');
    }
  }

  /// 把当前这张卡带进 AI 会话（不打断复习进度）。
  Future<void> _askAi() async {
    final queue = _queue;
    if (_index >= queue.length) return;
    final card = queue[_index];
    await startAiSessionWithCards(
      context,
      ref,
      cardIds: [card.id],
      ask: AiAskKind.explain,
    );
  }

  Future<void> _stop() async {
    final session = _session;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束本次复习？'),
        content: const Text('未评分的卡片会归还名额，下次可以继续。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('结束'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    _leaseTimer?.cancel();
    if (session != null) {
      await ref
          .read(reviewRepositoryProvider)
          .finishSession(
            sessionId: session.sessionId,
            now: DateTime.now().toUtc(),
          );
    }
    if (!mounted) return;
    context.go('/session');
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final reduceMotion = settings?.reducedMotion ?? false;

    final decksAsync = ref.watch(decksProvider);
    if (!decksAsync.isLoading && !_autoKick) {
      // 科目列表就绪即触发一次取卡；没有科目时也走一次，把 loading 收成空态。
      _autoKick = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _start();
      });
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SizedBox(
                    // 契约 §7.10：科目胶囊 / 明天 / 停止复习 三者同高同一行，
                    // 「明天」不带图标。高度取 36，比默认 TextButton 更紧凑但保持点击区。
                    height: 36,
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              height: 36,
                              child: PaperPill(
                                label: deck?.name ?? '未选择科目',
                                icon: Icons.menu_book_outlined,
                                selected: true,
                                trailingArrow: true,
                                onTap: () => _switchSubject(deck),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 56,
                          height: 36,
                          child: TextButton(
                            onPressed: (_session == null || _loading)
                                ? null
                                : _buryCurrent,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              '明天',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        // 把当前卡带进 AI 会话（契约 §2.4 AI 区）。
                        IconButton(
                          tooltip: '问 AI',
                          visualDensity: VisualDensity.compact,
                          onPressed: (_session == null || _loading)
                              ? null
                              : _askAi,
                          icon: const Icon(
                            Icons.auto_awesome_outlined,
                            size: 18,
                          ),
                        ),
                        TextButton(
                          onPressed: (_session == null || _loading)
                              ? null
                              : _stop,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            AppStrings.stopReview,
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: SessionProgress(
                    done: _index,
                    total: _queue.isEmpty ? 0 : _queue.length,
                  ),
                ),
                Expanded(child: _buildBody(t, deck, reduceMotion)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(PaperTheme t, Deck? deck, bool reduceMotion) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.error_outline,
        title: '取卡失败',
        hint: _error,
        action: FilledButton(
          onPressed: _start,
          child: const Text(AppStrings.retry),
        ),
      );
    }
    final queue = _queue;
    if (_cards.isEmpty || _index >= queue.length) {
      final filteredOut =
          _cards.isNotEmpty && _typeFilter != null && queue.isEmpty;
      return EmptyState(
        icon: filteredOut ? Icons.filter_alt_off_outlined : Icons.task_alt,
        title: filteredOut ? '这批里没有这种卡型' : AppStrings.sessionDone,
        hint: filteredOut ? '切回「全部」或者等下一批。' : AppStrings.sessionDoneHint,
        action: filteredOut
            ? OutlinedButton(
                onPressed: () => setState(() {
                  _typeFilter = null;
                  _index = 0;
                }),
                child: const Text('看全部卡型'),
              )
            : Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton(onPressed: _start, child: const Text('再开一批')),
                  OutlinedButton(
                    onPressed: () => context.go('/library'),
                    child: const Text('去卡库看看'),
                  ),
                  // v3.0.1 契约 §2.2：复习页空态里加「混合所有科目」入口；
                  // ≥2 个科目有到期卡时才渲染（组件内部判条件）。
                  const MixEntryInline(),
                ],
              ),
      );
    }

    final card = queue[_index];
    final maxWidth = MediaQuery.sizeOf(context).width;
    final cardMaxWidth = maxWidth >= 900 ? 800.0 : 600.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cardMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PaperCard(
                padding: EdgeInsets.zero,
                radius: t.radii.xl,
                elevated: true,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 56, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 契约 §7.2：卡型切换条并入卡片顶栏、右对齐，
                          // 右侧留 ≥64 避让书签丝带；<640 换行到第二行、整行右对齐。
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final compact = constraints.maxWidth < 420;
                              final chips = Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  for (final type in [
                                    null,
                                    ...NoteModelType.values,
                                  ])
                                    _TypeChip(
                                      label: type?.label ?? '全部',
                                      selected: _typeFilter == type,
                                      onTap: () => setState(() {
                                        _typeFilter = type;
                                        _index = 0;
                                        _showAnswer = false;
                                        _selectedOption = null;
                                      }),
                                    ),
                                ],
                              );
                              final badges = Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _FaceChip(label: card.modelType.label),
                                  const SizedBox(width: 8),
                                  _FaceChip(
                                    label: card.state.label,
                                    soft: true,
                                  ),
                                ],
                              );
                              if (compact) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: badges,
                                    ),
                                    const SizedBox(height: 8),
                                    Padding(
                                      padding: const EdgeInsets.only(right: 64),
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: chips,
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  badges,
                                  const Spacer(),
                                  Flexible(child: chips),
                                  // 书签丝带位（§7.2 右侧 ≥64）。
                                  const SizedBox(width: 64),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          ..._cardContent(card, t),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              '第 ${_index + 1} / ${queue.length} 张',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.colors.hint,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 20,
                      child: _Ribbon(color: t.colors.accent),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 原来固定 56 高，系统字号 1.3 倍时四档按钮会溢出（真机巡检抓到 5–17px）。
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: _buildControls(card, reduceMotion),
              ),
              const SizedBox(height: 12),
              if (_showAnswer)
                Center(
                  child: Text(
                    AppStrings.gradeHint,
                    style: TextStyle(fontSize: 12, color: t.colors.hint),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 选择题：题干 + 可点选项；选中后标出对错并给出建议评分。
  /// 其它卡型沿用原来的「正面 → 显示答案 → 背面」。
  List<Widget> _cardContent(CardItem card, PaperTheme t) {
    final titleStyle = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(fontSize: 24, height: 1.6, fontWeight: FontWeight.w600);
    final bodyStyle = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontSize: 17, height: 1.8, color: t.colors.text2);
    if (card.modelType != NoteModelType.choice) {
      // 填空卡答案 > 6 字符时，横线保持最大长度，答案在下方另起一行（契约 §7.6）。
      final targetAnswer = _targetClozeAnswer(card);
      final longClozeAnswer =
          card.modelType == NoteModelType.cloze &&
          _showAnswer &&
          targetAnswer.length > 6;
      return [
        CardFieldsView(
          card: card,
          showAnswer: false,
          store: ref.read(mediaStoreProvider),
          textStyle: titleStyle,
          // 契约 §2.12：默认关，设置 · 学习参数 里可开。
          autoPlayAudio:
              ref.watch(settingsProvider).valueOrNull?.audioAutoPlay ?? false,
        ),
        if (_showAnswer) ...[
          if (longClozeAnswer) ...[
            const SizedBox(height: 12),
            Text(
              '答案：$targetAnswer',
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                fontWeight: FontWeight.w600,
                color: t.colors.accentStrong,
              ),
            ),
          ],
          const SizedBox(height: 20),
          Divider(color: t.colors.border),
          const SizedBox(height: 20),
          ClozeAwareText(card: card, showAnswer: true, style: bodyStyle),
        ],
      ];
    }

    final correctIndex = card.choiceOptions.isEmpty
        ? 0
        : card.choiceAnswer.clamp(0, card.choiceOptions.length - 1);
    final answered = _selectedOption != null;
    final isRight = _selectedOption == correctIndex;
    return [
      Text(card.choiceQuestion, style: titleStyle),
      const SizedBox(height: 16),
      for (var i = 0; i < card.choiceOptions.length; i++) ...[
        _ChoiceOption(
          index: i,
          label: card.choiceOptions[i],
          answered: answered,
          selected: _selectedOption == i,
          correct: answered && i == correctIndex,
          wrongSelected: answered && _selectedOption == i && i != correctIndex,
          onTap: answered
              ? null
              : () => setState(() {
                  _selectedOption = i;
                  _showAnswer = true;
                }),
        ),
        const SizedBox(height: 8),
      ],
      if (answered) ...[
        const SizedBox(height: 2),
        Text(
          isRight ? '答对了' : '答错了，正确答案：${card.choiceOptions[correctIndex]}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isRight ? t.colors.success : t.colors.danger,
          ),
        ),
      ],
    ];
  }

  /// 当前填空卡目标空的答案（解析失败或非填空卡时返回空串）。
  String _targetClozeAnswer(CardItem card) {
    if (card.clozeText.isEmpty) return '';
    try {
      final template = ClozeTemplate.parse(card.clozeText);
      for (final part in template.parts) {
        if (part is ClozeBlankPart && part.ord == card.ord) return part.answer;
      }
    } on ClozeParseException {
      return '';
    }
    return '';
  }

  Widget _buildControls(CardItem card, bool reduceMotion) {
    final t = PaperTheme.of(context);
    if (card.modelType == NoteModelType.choice && _selectedOption == null) {
      return Center(
        child: Text(
          '选一个选项后评分',
          style: TextStyle(fontSize: 12, color: t.colors.hint),
        ),
      );
    }
    final suggested =
        card.modelType == NoteModelType.choice && _selectedOption != null
        ? (_selectedOption == card.choiceAnswer ? Grade.good : Grade.again)
        : null;
    final ratings = _ratingBar(suggested);
    if (reduceMotion) return _showAnswer ? ratings : _showAnswerButton();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: _showAnswer ? ratings : _showAnswerButton(),
    );
  }

  /// 契约 §3.2：显示答案按钮占满底部（100% × 56）。
  Widget _showAnswerButton() => SizedBox(
    key: const ValueKey('show-answer'),
    width: double.infinity,
    height: 56,
    child: FilledButton(
      onPressed: () => setState(() => _showAnswer = true),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      child: const Text(AppStrings.showAnswer),
    ),
  );

  /// 四档评分：只显示档位词，不带预计间隔（契约 §7.9）；
  /// 统一浅底 + 同色系深字，良好用 heat[1] 浅桃底。
  Widget _ratingBar(Grade? suggested) {
    final t = PaperTheme.of(context);
    final colors = <Grade, Color>{
      Grade.again: t.colors.danger,
      Grade.hard: t.colors.warning,
      Grade.good: t.colors.accentStrong,
      Grade.easy: t.colors.success,
    };
    return Row(
      key: const ValueKey('ratings'),
      children: [
        for (final grade in Grade.values)
          GradeButton(
            label: grade.label,
            color: colors[grade]!,
            background: grade == Grade.good ? t.colors.heat[1] : null,
            highlighted: grade == suggested,
            onPressed: () => _grade(grade),
          ),
      ],
    );
  }

  Future<void> _switchSubject(Deck? current) async {
    final decks = ref.read(decksProvider).valueOrNull ?? const <Deck>[];
    if (decks.isEmpty) return;
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                AppStrings.switchSubject,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            for (final deck in decks)
              ListTile(
                dense: true,
                title: Text(deck.name),
                trailing: (current?.id == deck.id)
                    ? const Icon(Icons.check, size: 18)
                    : null,
                onTap: () => Navigator.pop(context, deck.id),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await ref.read(settingsProvider.notifier).selectDeck(selected);
    if (!mounted) return;
    await _start();
  }
}

class _ChoiceOption extends StatelessWidget {
  const _ChoiceOption({
    required this.index,
    required this.label,
    required this.answered,
    required this.selected,
    required this.correct,
    required this.wrongSelected,
    this.onTap,
  });

  final int index;
  final String label;
  final bool answered;
  final bool selected;
  final bool correct;
  final bool wrongSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final Color border;
    final Color background;
    final Color foreground;
    IconData? trailing;
    if (wrongSelected) {
      border = t.colors.danger;
      background = t.colors.danger.withValues(alpha: 0.10);
      foreground = t.colors.danger;
      trailing = Icons.close;
    } else if (correct) {
      border = t.colors.success;
      background = t.colors.success.withValues(alpha: 0.10);
      foreground = t.colors.success;
      trailing = Icons.check;
    } else if (selected) {
      border = t.colors.accentStrong;
      background = t.colors.accentSoft;
      foreground = t.colors.accentStrong;
    } else {
      border = t.colors.border;
      background = t.colors.surface2;
      foreground = t.colors.text2;
    }
    final emphasized = selected || correct || wrongSelected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radii.md),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: border, width: emphasized ? 2 : 1),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Text(
                  String.fromCharCode(65 + index),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: foreground,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Icon(trailing, size: 16, color: foreground),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 卡型切换条上的小胶囊（全部 / 正反面 / 填空 / 选择）。
class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? t.colors.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? t.colors.accent.withValues(alpha: 0.45)
                  : t.colors.border,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? t.colors.accentStrong : t.colors.text3,
            ),
          ),
        ),
      ),
    );
  }
}

class _FaceChip extends StatelessWidget {
  const _FaceChip({required this.label, this.soft = false});

  final String label;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: soft ? t.colors.surface2 : t.colors.accentSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            soft ? Icons.timelapse : Icons.description_outlined,
            size: 12,
            color: t.colors.hint,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: t.colors.text2,
            ),
          ),
        ],
      ),
    );
  }
}

class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _RibbonClipper(),
      child: Container(
        width: 22,
        height: 44,
        color: color.withValues(alpha: 0.85),
      ),
    );
  }
}

class _RibbonClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 8)
      ..lineTo(0, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
