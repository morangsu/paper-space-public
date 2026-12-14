import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/cloze.dart';
import '../cards/card_fields_view.dart';
import '../cards/cloze_view.dart';
import '../cards/models.dart';
import 'fsrs.dart';
import 'review_repository.dart';

/// /review/mix —— 多学科混合复习（v3.0.1 契约 §2.5 / §2.7）。
///
/// 与单科复习页的关键差别：
///   - 卡片来自多个科目，**全局按 due 升序**，不按科目轮转
///   - 卡片右上角带科目胶囊；顶栏是「混合复习（n 科目）」
///   - 某科用尽时提示「{科目} 已完成」，队列继续走其它科目
///   - 统计口径完全不变：每张卡仍记在它所属科目的日志里
class MixReviewPage extends ConsumerStatefulWidget {
  const MixReviewPage({super.key});

  @override
  ConsumerState<MixReviewPage> createState() => _MixReviewPageState();
}

class _MixReviewPageState extends ConsumerState<MixReviewPage> {
  MixSessionStart? _session;
  List<CardItem> _cards = const [];
  int _index = 0;
  bool _showAnswer = false;
  int? _selectedOption;
  bool _loading = true;
  String? _error;
  DateTime _shownAt = DateTime.now().toUtc();
  Timer? _leaseTimer;

  bool _autoKick = false;

  /// 卡型筛选：null = 不限，跟随队列原顺序。
  NoteModelType? _typeFilter;

  /// 本次会话里每个科目还剩几张未评的卡（用尽时提示「已完成」）。
  final Set<int> _finishedDecks = {};

  List<CardItem> get _queue => _typeFilter == null
      ? _cards
      : _cards.where((c) => c.modelType == _typeFilter).toList(growable: false);

  /// 卡片 id → 科目 id（科目胶囊靠它）。
  Map<int, int> get _deckOfCard {
    final s = _session;
    if (s == null) return const {};
    return {
      for (var i = 0; i < s.cardIds.length; i++) s.cardIds[i]: s.cardDeckIds[i],
    };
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = DateTime.now().toUtc();
      final repo = ref.read(reviewRepositoryProvider);
      await repo.expireStaleSessions(now: now);
      final settings = await ref.read(mixSettingsStoreProvider).load();
      final session = await repo.startMixedSession(
        now: now,
        settings: settings,
      );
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
        _finishedDecks.clear();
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
        _markFinishedDecks();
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
        // 带上会话 id：结算页要按本次会话统计，不能数今天所有日志
        // （真机上因此显示 12 张，而本次只评了 11 张）。
        context.go('/review/mix/result?s=${Uri.encodeComponent(session.sessionId)}');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// 记录「某个科目在本次会话里的卡都评完了」。
  ///
  /// 契约 §2.5：某科用尽时给徽标 + 一句「混合队列继续走其它科目」，
  /// 免得用户以为复习卡住或数据丢了。
  void _markFinishedDecks() {
    final session = _session;
    if (session == null) return;
    final remaining = <int>{};
    for (var i = _index; i < _cards.length; i++) {
      final deckId = _deckOfCard[_cards[i].id];
      if (deckId != null) remaining.add(deckId);
    }
    for (final deckId in session.deckNames.keys) {
      if (!remaining.contains(deckId) && !_finishedDecks.contains(deckId)) {
        _finishedDecks.add(deckId);
      }
    }
  }

  Future<void> _stop() async {
    final session = _session;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束本次混合复习？'),
        content: const Text('未评分的卡片会归还各科名额，下次可以继续。'),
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
    context.go('/overview');
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final reduceMotion = settings?.reducedMotion ?? false;

    // 首次进来就取卡；decks 加载完成再触发，避免拿到空科目表。
    final decksAsync = ref.watch(decksProvider);
    if (!decksAsync.isLoading && !_autoKick) {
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
                    height: 36,
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: _MixPill(
                              label: _mixLabel,
                              count: _queue.isEmpty
                                  ? 0
                                  : (_queue.length - _index).clamp(0, 999),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 64,
                          height: 36,
                          child: TextButton(
                            onPressed: (_session == null || _loading)
                                ? null
                                : _stop,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              AppStrings.stopReview,
                              style: TextStyle(fontSize: 13),
                            ),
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
                if (_finishedDecks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: _FinishedBanner(
                      names: [
                        for (final id in _finishedDecks)
                          _session?.deckNames[id] ?? '某科目',
                      ],
                    ),
                  ),
                Expanded(child: _buildBody(t, reduceMotion)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _mixLabel {
    final s = _session;
    if (s == null) return '混合复习';
    return '混合复习（${s.deckCount} 科目）';
  }

  Widget _buildBody(PaperTheme t, bool reduceMotion) {
    if (_loading) return const Center(child: CircularProgressIndicator());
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
      // 没有任何卡可混合：多半是只有一个科目有到期卡（契约 §2.2 要求隐藏入口）。
      final noneAtAll = _session == null;
      return EmptyState(
        icon: noneAtAll
            ? Icons.merge_type
            : (filteredOut ? Icons.filter_alt_off_outlined : Icons.task_alt),
        title: noneAtAll
            ? '没有可以混合复习的科目'
            : (filteredOut ? '这批里没有这种卡型' : AppStrings.sessionDone),
        hint: noneAtAll
            ? '混合复习需要至少 2 个科目今天都有到期卡。'
            : (filteredOut ? '切回「全部」或者等下一批。' : AppStrings.sessionDoneHint),
        action: noneAtAll
            ? OutlinedButton(
                onPressed: () => context.go('/review'),
                child: const Text('回单科复习'),
              )
            : (filteredOut
                  ? OutlinedButton(
                      onPressed: () => setState(() {
                        _typeFilter = null;
                        _index = 0;
                      }),
                      child: const Text('看全部卡型'),
                    )
                  : OutlinedButton(
                      onPressed: () => context.go('/review'),
                      child: const Text('回单科复习'),
                    )),
      );
    }

    final card = queue[_index];
    final deckId = _deckOfCard[card.id];
    final deckName = deckId == null ? null : _session?.deckNames[deckId];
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
                                    _MixTypeChip(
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
                                  _MixFaceChip(label: card.modelType.label),
                                  const SizedBox(width: 8),
                                  _MixFaceChip(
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
                    // 契约 §2.5：卡片右上角（书签丝带左侧）显示科目名小胶囊。
                    if (deckName != null)
                      Positioned(
                        top: 16,
                        right: 56,
                        child: _DeckTag(name: deckName),
                      ),
                    Positioned(
                      top: 0,
                      right: 20,
                      child: _MixRibbon(color: t.colors.accent),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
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

  List<Widget> _cardContent(CardItem card, PaperTheme t) {
    final titleStyle = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(fontSize: 24, height: 1.6, fontWeight: FontWeight.w600);
    final bodyStyle = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontSize: 17, height: 1.8, color: t.colors.text2);
    if (card.modelType != NoteModelType.choice) {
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
        _MixChoiceOption(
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

  Widget _showAnswerButton() => SizedBox(
    key: const ValueKey('mix-show-answer'),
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

  Widget _ratingBar(Grade? suggested) {
    final t = PaperTheme.of(context);
    final colors = <Grade, Color>{
      Grade.again: t.colors.danger,
      Grade.hard: t.colors.warning,
      Grade.good: t.colors.accentStrong,
      Grade.easy: t.colors.success,
    };
    return Row(
      key: const ValueKey('mix-ratings'),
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
}

/// 顶栏胶囊：「混合复习（n 科目）」+ 剩余张数。
class _MixPill extends StatelessWidget {
  const _MixPill({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: t.colors.accentSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.colors.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.merge_type, size: 14, color: t.colors.accentStrong),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              count > 0 ? '$label · 还剩 $count' : label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: t.colors.accentStrong,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 卡片右上角的科目小胶囊。
class _DeckTag extends StatelessWidget {
  const _DeckTag({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: t.colors.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.colors.border),
      ),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, color: t.colors.text3),
      ),
    );
  }
}

/// 某科目用尽时的提示条。
class _FinishedBanner extends StatelessWidget {
  const _FinishedBanner({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: t.colors.surface2,
          borderRadius: BorderRadius.circular(t.radii.md),
          border: Border.all(color: t.colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 14, color: t.colors.success),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${names.join('、')} 已完成 · 队列继续走其它科目',
                style: TextStyle(fontSize: 11, color: t.colors.text3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MixTypeChip extends StatelessWidget {
  const _MixTypeChip({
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

class _MixFaceChip extends StatelessWidget {
  const _MixFaceChip({required this.label, this.soft = false});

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

class _MixChoiceOption extends StatelessWidget {
  const _MixChoiceOption({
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

class _MixRibbon extends StatelessWidget {
  const _MixRibbon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _MixRibbonClipper(),
      child: Container(
        width: 22,
        height: 44,
        color: color.withValues(alpha: 0.85),
      ),
    );
  }
}

class _MixRibbonClipper extends CustomClipper<Path> {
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
