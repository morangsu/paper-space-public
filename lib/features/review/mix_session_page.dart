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
import '../../app/app_shell.dart';
import '../cards/models.dart';
import '../decks/models.dart';
import 'fsrs.dart';
import 'review_choice_options.dart';
import 'review_chips.dart';
import 'review_controls.dart';
import 'review_dictation_panel.dart';
import 'review_input_mode.dart';
import 'review_repository.dart';
import 'card_snapshot.dart';
import 'review_stage.dart';
import '../settings/settings_repository.dart';
import '../tts/tts_review_auto_read.dart';
import '../tts/tts_speak_button.dart';

/// 一次可撤销评分的完整记录（v3.18，混合页）。
///
/// 与单科复习页的 _UndoRecord 同构：卡片快照、评分时间、兄弟卡 id、
/// 以及退回时需要的队列下标。混合页也走 `submitReview`（内部执行 FSRS），
/// 所以同样需要撤销。
class _MixUndoRecord {
  const _MixUndoRecord({
    required this.cardId,
    required this.index,
    required this.reviewedAt,
    required this.snapshot,
    required this.siblingIds,
  });

  final int cardId;
  final int index;
  final DateTime reviewedAt;
  final CardSnapshot snapshot;
  final List<int> siblingIds;
}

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

class _MixReviewPageState extends ConsumerState<MixReviewPage>
    with TtsReviewAutoRead<MixReviewPage> {
  MixSessionStart? _session;
  List<CardItem> _cards = const [];
  int _index = 0;
  bool _showAnswer = false;
  int? _selectedOption;
  bool _loading = true;
  String? _error;
  DateTime _shownAt = DateTime.now().toUtc();
  Timer? _leaseTimer;

  final TextEditingController _dictationController = TextEditingController();
  bool? _dictationCorrect;

  bool _autoKick = false;

  /// 卡型筛选：null = 不限，跟随队列原顺序。
  NoteModelType? _typeFilter;

  /// 本次会话里每个科目还剩几张未评的卡（用尽时提示「已完成」）。
  final Set<int> _finishedDecks = {};

  /// 恢复时会话里**已经做过**的张数与本轮总数（v3.16）。
  ///
  /// 光看 _index/_queue.length 会显示 0/18，用户会以为进度被重置；
  /// 实际是「本轮 23 张里已做 2 张，还剩 21」。与单科复习页同一口径。
  int _resumedDone = 0;
  int _resumedTotal = 0;

  /// 自动接上下一批时的轻提示（不挡操作）。
  bool _continuedHint = false;
  Timer? _continueHintTimer;

  /// 撤销所需的上一次评分快照（v3.18）。
  ///
  /// 混合页同样走 submitReview，内部会执行 FSRS 计算并改写卡片状态；
  /// 点错档位和单科页一样代价大，所以加入撤销。只保留最后一次。
  _MixUndoRecord? _undo;
  Timer? _undoTimer;
  static const _undoWindow = Duration(seconds: 10);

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
    stopTts();
    _dictationController.dispose();
    _leaseTimer?.cancel();
    _undoTimer?.cancel();
    _continueHintTimer?.cancel();
    // v3.16：**离开页面不结束会话**，故意留着供下次恢复。
    //
    // 第一版这里写成了 dispose 里调 finishSession 归还预留，那是错的：
    // 会话一结束（status 变 1）就永远恢复不了，用户退出再回来还是新一批，
    // 进度照样丢——等于用一个 bug 换另一个。
    //
    // 真正的解法是恢复：会话留着，下次进来复用同一个会话，
    // 也就不会新开一批、不会叠加预留。额度的问题由「不重复开批」自然消失，
    // 而不是靠提前归还。
    //
    // 用户真的一去不回时，5 分钟租约到期由 expireStaleSessions 归还。
    super.dispose();
  }

  Future<void> _start() async {
    await _loadBatch();
  }

  /// 取一批卡；拿到下一批（或恢复未完成会话）返回 true。
  Future<bool> _loadBatch({bool keepLoadingWhenEmpty = false}) async {
    stopTts();
    resetTtsAutoRead();
    _dictationController.clear();
    _dictationCorrect = null;
    _continueHintTimer?.cancel();
    if (ref.read(restoreGateProvider)) {
      setState(() {
        _loading = false;
        _error = '正在恢复数据，恢复完成后即可继续复习。';
        _continuedHint = false;
      });
      return false;
    }
    _undoTimer?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _undo = null;
      _continuedHint = false;
    });
    try {
      final now = DateTime.now().toUtc();
      final repo = ref.read(reviewRepositoryProvider);
      await repo.expireStaleSessions(now: now);
      try {
        await ref.read(optionShuffleProvider.future);
      } catch (_) {
        // 设置读不到时按默认开处理，不阻断复习。
      }
      final settings = await ref.read(mixSettingsStoreProvider).load();
      // v3.9：把「父科目」展开成「父 + 全部子科目」再取卡。
      // 之前这里是精确按 deck_id 取的，子科目的卡一张都进不来，
      // 而单科复习从 v3.3 起就合并子科目了——两个入口语义不一致。
      final tree = ref.read(deckTreeProvider);

      // v3.16：优先**接着上次做**。
      //
      // 只有今天还有未完成的混合会话时才恢复。不恢复的话每次都新开一批：
      // 上一批的预留留在库里要等 5 分钟租约才归还，来回进出几次
      // 各科 reserved_review 就叠加起来，当天的额度被悄悄吃掉。
      final resume = await repo.resumableMixedSession(now: now);
      if (resume != null) {
        final cards = <CardItem>[];
        for (final id in resume.cardIds) {
          final card = await ref.read(cardRepositoryProvider).findCard(id);
          if (card != null) cards.add(card);
        }
        if (!mounted) return false;
        if (cards.isNotEmpty) {
          setState(() {
            _session = MixSessionStart(
              sessionId: resume.sessionId,
              cardIds: resume.cardIds,
              cardDeckIds: resume.cardDeckIds,
              deckNames: resume.deckNames,
              reservedReviewByDeck: resume.reservedReviewByDeck,
              reservedNewByDeck: resume.reservedNewByDeck,
              expiresAt: resume.expiresAt,
            );
            _cards = cards;
            _index = 0;
            _showAnswer = false;
            _selectedOption = null;
            _dictationController.clear();
            _dictationCorrect = null;
            _loading = false;
            _shownAt = DateTime.now().toUtc();
            _resumedDone = resume.total - resume.remaining;
            _resumedTotal = resume.total;
            _finishedDecks.clear();
            _typeFilter = null;
          });
          _leaseTimer?.cancel();
          _leaseTimer = Timer.periodic(
            const Duration(seconds: 30),
            (_) => repo.renewLease(
              sessionId: resume.sessionId,
              now: DateTime.now().toUtc(),
            ),
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('接着上次继续，还剩 ${resume.remaining} 张')),
            );
          }
          return true;
        }
      }

      final session = await repo.startMixedSession(
        now: now,
        settings: settings,
        scopeOfDeck: (deckId) => tree.subtreeIds(deckId),
      );
      final cards = <CardItem>[];
      if (session != null) {
        for (final id in session.cardIds) {
          final card = await ref.read(cardRepositoryProvider).findCard(id);
          if (card != null) cards.add(card);
        }
      }
      if (!mounted) return false;
      if (session == null || cards.isEmpty) {
        if (session != null) {
          await repo.finishSession(
            sessionId: session.sessionId,
            now: DateTime.now().toUtc(),
          );
          if (!mounted) return false;
        }
        if (!keepLoadingWhenEmpty) {
          setState(() {
            _session = null;
            _cards = const [];
            _index = 0;
            _showAnswer = false;
            _selectedOption = null;
            _dictationController.clear();
            _dictationCorrect = null;
            _loading = false;
            _shownAt = DateTime.now().toUtc();
            _finishedDecks.clear();
            _resumedDone = 0;
            _resumedTotal = 0;
            _typeFilter = null;
          });
        }
        return false;
      }
      setState(() {
        _session = session;
        _cards = cards;
        _index = 0;
        _showAnswer = false;
        _selectedOption = null;
        _dictationController.clear();
        _dictationCorrect = null;
        _loading = false;
        _shownAt = DateTime.now().toUtc();
        _finishedDecks.clear();
        // 新开一批：进度从 0 起算，且这个会话还没结算过。
        _resumedDone = 0;
        _resumedTotal = 0;
        _typeFilter = null;
      });
      _leaseTimer?.cancel();
      _leaseTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => repo.renewLease(
          sessionId: session.sessionId,
          now: DateTime.now().toUtc(),
        ),
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _error = '$e';
        _loading = false;
      });
      return false;
    }
  }

  /// 结束当前一批；有下一批就留在混合页直接续上，否则进结算页。
  Future<void> _finishBatchAndContinue(String sessionId) async {
    _leaseTimer?.cancel();
    _undoTimer?.cancel();
    if (mounted) {
      setState(() {
        _loading = true;
        _undo = null;
        _continuedHint = false;
      });
    }
    try {
      await ref
          .read(reviewRepositoryProvider)
          .finishSession(
            sessionId: sessionId,
            now: DateTime.now().toUtc(),
          );
      if (!mounted) return;
      final continued = await _loadBatch(keepLoadingWhenEmpty: true);
      if (!mounted) return;
      if (!continued) {
        context.go(
          '/review/mix/result?s=${Uri.encodeComponent(sessionId)}',
        );
        return;
      }
      _showContinuedHint();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _showContinuedHint() {
    if (!mounted) return;
    _continueHintTimer?.cancel();
    setState(() => _continuedHint = true);
    _continueHintTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _continuedHint = false);
    });
  }

  Future<void> _grade(Grade grade) async {
    stopTts();
    final session = _session;
    final queue = _queue;
    if (session == null || _index >= queue.length) return;
    final card = queue[_index];
    final at = DateTime.now().toUtc();
    final elapsedMs = at.difference(_shownAt).inMilliseconds;
    // v3.18：混合页也走 submitReview，里面执行的是真正的 FSRS
    // （engine.review 会改写 state/stability/difficulty/due），
    // 所以和单科页一样，评分前抓快照，供「刚点错立刻撤」。
    final snapshot = await _captureSnapshot(card.id);
    final siblings = _siblingIdsOf(card);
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
      if (snapshot != null) {
        _armUndo(
          _MixUndoRecord(
            cardId: card.id,
            index: _index,
            reviewedAt: at,
            snapshot: snapshot,
            siblingIds: siblings,
          ),
        );
      }
      setState(() {
        _index += 1;
        _showAnswer = false;
        _selectedOption = null;
        _dictationController.clear();
        _dictationCorrect = null;
        _shownAt = DateTime.now().toUtc();
        _markFinishedDecks();
      });
      if (_index >= queue.length) {
        await _finishBatchAndContinue(session.sessionId);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// 读一张卡的当前快照，供撤销用。读不到就返回 null（撤销按钮不显示）。
  Future<CardSnapshot?> _captureSnapshot(int cardId) async {
    try {
      return await ref.read(reviewRepositoryProvider).snapshotOf(cardId);
    } on Object {
      return null;
    }
  }

  /// 同一笔记下的其它卡（评分时会被自动埋藏，撤销要一并恢复）。
  List<int> _siblingIdsOf(CardItem card) => [
    for (final c in _cards)
      if (c.noteId == card.noteId && c.id != card.id) c.id,
  ];

  /// 显示撤销按钮并启动倒计时。
  void _armUndo(_MixUndoRecord record) {
    _undoTimer?.cancel();
    setState(() => _undo = record);
    _undoTimer = Timer(_undoWindow, () {
      if (mounted) setState(() => _undo = null);
    });
  }

  /// 撤销上一次评分：数据回滚 + UI 退回那一张卡。
  Future<void> _undoLast() async {
    final undo = _undo;
    final session = _session;
    if (undo == null || session == null) return;
    _undoTimer?.cancel();
    setState(() => _undo = null);
    try {
      await ref
          .read(reviewRepositoryProvider)
          .undoLastReview(
            sessionId: session.sessionId,
            cardId: undo.cardId,
            reviewedAt: undo.reviewedAt,
            snapshot: undo.snapshot,
            siblingCardIds: undo.siblingIds,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      stopTts();
      resetTtsAutoRead();
      setState(() {
        // 退回被撤销的那一张：_index 指向它，并重置答题态。
        _index = undo.index;
        _showAnswer = false;
        _selectedOption = null;
        _dictationController.clear();
        _dictationCorrect = null;
        _shownAt = DateTime.now().toUtc();
        _recomputeFinishedDecks();
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已撤销，这张卡回到待复习')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('撤销失败：$e')));
    }
  }

  /// 撤销后重新计算「哪些科目已完成」：刚评完的科目可能因为退回而不再完成。
  void _recomputeFinishedDecks() {
    _finishedDecks.clear();
    _markFinishedDecks();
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
    stopTts();
    _leaseTimer?.cancel();
    _undoTimer?.cancel();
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
    cacheTts();
    final t = PaperTheme.of(context);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final reduceMotion = settings?.reducedMotion ?? false;
    final shuffleOptions = ref.watch(optionShuffleProvider).valueOrNull ?? true;
    final currentCard = _index < _queue.length ? _queue[_index] : null;
    final globalMode = settings?.reviewInputMode ?? ReviewInputMode.normal;
    final currentDeckId = currentCard == null
        ? null
        : _deckOfCard[currentCard.id];
    final currentDeck = ref.watch(deckTreeProvider).byId(currentDeckId);
    final currentMode = currentDeck?.config.reviewInputMode ?? globalMode;
    final currentDictation = currentCard == null
        ? null
        : dictationForCard(currentCard);
    final hideTopTts = currentMode.usesAudio && currentDictation != null;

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
                        if (currentCard != null && !hideTopTts)
                          TtsSpeakButton(
                            card: currentCard,
                            showAnswer: _showAnswer,
                          ),
                        SizedBox(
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
                              maxLines: 1,
                              softWrap: false,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SessionProgress(
                        done: _index + _resumedDone,
                        total: _queue.isEmpty
                            ? 0
                            : (_queue.length + _resumedDone > _resumedTotal
                                  ? _queue.length + _resumedDone
                                  : _resumedTotal),
                      ),
                      if (_continuedHint) ...[
                        const SizedBox(height: 4),
                        Text(
                          '本轮完成，已继续下一批',
                          key: const ValueKey('mix-continued-hint'),
                          style: TextStyle(
                            fontSize: 12,
                            color: t.colors.hint,
                          ),
                        ),
                      ],
                    ],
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
                Expanded(
                  child: _buildBody(t, reduceMotion, shuffleOptions, settings),
                ),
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

  Widget _buildBody(
    PaperTheme t,
    bool reduceMotion,
    bool shuffleOptions,
    AppSettings? settings,
  ) {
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
    final cardDeck = ref.watch(deckTreeProvider).byId(deckId);
    final globalMode = settings?.reviewInputMode ?? ReviewInputMode.normal;
    final deckOverride = cardDeck?.config.reviewInputMode;
    final savedMode = deckOverride ?? globalMode;
    final dictation = savedMode.isDictation ? dictationForCard(card) : null;
    final effectiveMode = dictation == null
        ? ReviewInputMode.normal
        : savedMode;
    if (effectiveMode == ReviewInputMode.normal) {
      maybeAutoRead(card, _showAnswer, settings);
    } else if (effectiveMode == ReviewInputMode.listening) {
      maybeAutoReadDictation(
        card,
        speechText: dictation!.speechText,
        enabled: settings?.ttsEnabled == true,
      );
    }
    final content = <Widget>[
      if (savedMode.isDictation && dictation == null)
        _dictationUnsupportedHint(t),
      if (effectiveMode.isDictation)
        ..._dictationContent(card, dictation!, effectiveMode, settings)
      else
        ..._cardContent(card, t, shuffleOptions),
    ];
    final deckName = deckId == null ? null : _session?.deckNames[deckId];
    final maxWidth = MediaQuery.sizeOf(context).width;
    final cardMaxWidth = maxWidth >= 900 ? 800.0 : 600.0;

    // v3.8：与单科复习页同一套 ReviewStage —— 答题区固定、按钮/四档同位、
    // 「第几张」挂在卡片外面。混合页额外把科目胶囊放进 trailingBadge。
    // 与单科复习页同样的底部让位（量法与理由见那一处注释）。
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        navContentBottomInset(context) - 16,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cardMaxWidth),
          child: ReviewStage(
            trailingBadge: deckName == null ? null : _DeckTag(name: deckName),
            ribbon: _MixRibbon(color: t.colors.accent),
            header: _stageHeader(card, t),
            content: content,
            controls: _buildControls(
              card,
              reduceMotion,
              savedMode,
              dictation,
              cardDeck,
              deckOverride,
              globalMode,
              settings?.ttsEnabled == true,
            ),
            footerHint: _showAnswer ? AppStrings.gradeHint : null,
          ),
        ),
      ),
    );
  }

  /// 卡片顶栏：卡型 / 状态徽标 + 卡型筛选条（与单科复习页同一条规则：
  /// 优先同一行，实测放不下才把筛选条整排落到第二行）。
  Widget _stageHeader(CardItem card, PaperTheme t) {
    final labels = <NoteModelType?>[null, ...NoteModelType.values];
    return CardStageHeader(
      badges: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReviewFaceChip(label: card.modelType.label),
          const SizedBox(width: 8),
          ReviewFaceChip(label: card.state.label, soft: true),
        ],
      ),
      badgeLabels: [card.modelType.label, card.state.label],
      chipLabels: [for (final type in labels) type?.label ?? '全部'],
      // 右上角科目胶囊在飘带左侧（right: 62，宽至多 140 + 内边距）。
      // 给「飘带 + 科目胶囊」整体让位，避免宽屏不折行时胶囊压住筛选条。
      rightReserve: 62 + 140 + 8,
      isSelected: (i) => _typeFilter == labels[i],
      onChipTap: (i) {
        stopTts();
        resetTtsAutoRead();
        setState(() {
          _typeFilter = labels[i];
          _index = 0;
          _showAnswer = false;
          _selectedOption = null;
          _dictationController.clear();
          _dictationCorrect = null;
        });
      },
      chipBuilder: (label, selected, onTap) =>
          ReviewTypeChip(label: label, selected: selected, onTap: onTap),
    );
  }

  List<Widget> _cardContent(CardItem card, PaperTheme t, bool shuffleOptions) {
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
      ReviewChoiceOptions(
        card: card,
        selectedOption: _selectedOption,
        shuffleOptions: shuffleOptions,
        sessionSeed: _session?.sessionId ?? '',
        onSelected: answered
            ? null
            : (original) {
                stopTts();
                setState(() {
                  _selectedOption = original;
                  _showAnswer = true;
                });
              },
      ),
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

  Widget _dictationUnsupportedHint(PaperTheme t) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: t.colors.surface2,
      borderRadius: BorderRadius.circular(t.radii.md),
      border: Border.all(color: t.colors.border),
    ),
    child: Text(
      '这张卡没有可默写的文字答案，已按普通模式显示。',
      style: TextStyle(fontSize: 12, color: t.colors.text2),
    ),
  );

  List<Widget> _dictationContent(
    CardItem card,
    DictationContent content,
    ReviewInputMode mode,
    AppSettings? settings,
  ) => [
    ReviewDictationPanel(
      key: ValueKey('${_session?.sessionId}:${card.id}:${mode.wire}'),
      card: card,
      content: content,
      mode: mode,
      controller: _dictationController,
      submitted: _showAnswer,
      correct: _dictationCorrect,
      ttsEnabled: settings?.ttsEnabled == true,
      onSubmit: () => _submitDictation(content),
      onViewAnswer: _viewDictationAnswer,
      onPlay: ({required bool slow}) =>
          speakDictation(content.speechText, slow: slow),
      onOpenTts: () {
        stopTts();
        context.push('/settings/tts');
      },
    ),
  ];

  void _submitDictation(DictationContent content) {
    final input = _dictationController.text;
    if (input.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先输入答案')));
      return;
    }
    FocusScope.of(context).unfocus();
    stopTts();
    final correct = dictationMatches(input, content.answer);
    setState(() {
      _dictationCorrect = correct;
      _showAnswer = true;
    });
  }

  void _viewDictationAnswer() {
    FocusScope.of(context).unfocus();
    stopTts();
    setState(() {
      _dictationCorrect = null;
      _showAnswer = true;
    });
  }

  /// 快速切换只写入当前卡所属科目的覆盖；null = 跟随全局。
  Future<void> _setDeckMode(Deck? deck, ReviewInputMode? mode) async {
    if (deck == null) return;
    final currentOverride = deck.config.reviewInputMode;
    if (mode == currentOverride) return;
    if (mode == ReviewInputMode.listening &&
        ref.read(settingsProvider).valueOrNull?.ttsEnabled != true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先在「朗读与听写」中启用朗读')));
      return;
    }
    stopTts();
    resetTtsAutoRead();
    FocusScope.of(context).unfocus();
    setState(() {
      _showAnswer = false;
      _selectedOption = null;
      _dictationController.clear();
      _dictationCorrect = null;
    });
    final latest =
        ref.read(deckTreeProvider).byId(deck.id)?.config ?? deck.config;
    final next = mode == null
        ? latest.copyWith(clearReviewInputMode: true)
        : latest.copyWith(reviewInputMode: mode);
    try {
      await ref.read(decksProvider.notifier).updateConfig(deck.id, next);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('切换模式失败：$e')));
    }
  }

  /// 底部操作区交给共享组件（v3.8）。
  ///
  /// 这里原来是自己的一份拷贝，v3.8 给「显示答案」加 80% 透明度时漏改了，
  /// 两页视觉不一致——正是抽出共享组件要解决的问题。
  Widget _buildControls(
    CardItem card,
    bool reduceMotion,
    ReviewInputMode savedMode,
    DictationContent? dictation,
    Deck? cardDeck,
    ReviewInputMode? deckOverride,
    ReviewInputMode globalMode,
    bool ttsEnabled,
  ) {
    final effectiveMode = dictation == null
        ? ReviewInputMode.normal
        : savedMode;
    final dictating = effectiveMode.isDictation;
    final suggested = !dictating || !_showAnswer
        ? null
        : (_dictationCorrect == true
              ? Grade.good
              : (_dictationCorrect == false ? Grade.again : null));
    return ReviewControls(
      card: card,
      selectedOption: dictating ? null : _selectedOption,
      showAnswer: _showAnswer,
      reduceMotion: reduceMotion,
      onGrade: _grade,
      onShowAnswer: dictating
          ? () => _submitDictation(dictation!)
          : () {
              stopTts();
              setState(() => _showAnswer = true);
            },
      onUndo: _undo == null ? null : _undoLast,
      keyPrefix: 'mix-',
      globalMode: globalMode,
      deckOverride: deckOverride,
      onModeSelected: (mode) => _setDeckMode(cardDeck, mode),
      onFollowGlobal: () => _setDeckMode(cardDeck, null),
      listeningEnabled: ttsEnabled,
      revealLabel: dictating ? '核对答案' : AppStrings.showAnswer,
      choiceSelectionEnabled: !dictating,
      suggestedGrade: suggested,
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
