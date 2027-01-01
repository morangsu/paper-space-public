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
import '../decks/deck_picker.dart';
import '../decks/models.dart';
import '../settings/settings_repository.dart';
import '../tts/tts_review_auto_read.dart';
import '../tts/tts_speak_button.dart';
import 'fsrs.dart';
import '../../app/app_shell.dart';
import 'mix_entry.dart';
import 'review_choice_options.dart';
import 'review_chips.dart';
import 'review_controls.dart';
import 'review_dictation_panel.dart';
import 'review_input_mode.dart';
import 'review_repository.dart';
import 'card_snapshot.dart';
import 'review_stage.dart';

/// 一次可撤销评分的完整记录（v3.14）。
///
/// 除了数据回滚所需的一切（快照、时间、兄弟卡），还带着 UI 退回所需的
/// [index]——撤销不只是改数据，还要把用户带回那张卡。
class _UndoRecord {
  const _UndoRecord({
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

class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key});

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage>
    with TtsReviewAutoRead<ReviewPage> {
  SessionStart? _session;
  List<CardItem> _cards = const [];
  int _index = 0;
  bool _showAnswer = false;
  int? _selectedOption;
  bool _loading = true;
  String? _error;
  DateTime _shownAt = DateTime.now().toUtc();
  Timer? _leaseTimer;

  /// 默写/听写输入框；切换卡片、切换模式、评分后清空。
  final TextEditingController _dictationController = TextEditingController();

  /// 默写/听写核对结果；null 表示未提交（或直接看了答案）。
  bool? _dictationCorrect;

  /// 撤销所需的上一次评分快照（v3.14）。
  ///
  /// 只保留**最后一次**：撤销是「刚点错，立刻撤」，堆栈没有意义，
  /// 而且留着多条会诱使用户去撤很久以前的评分——那需要重算整条 FSRS 链，
  /// 数据风险远大于收益。
  _UndoRecord? _undo;
  Timer? _undoTimer;

  /// 撤销窗口。
  ///
  /// 第一版 6 秒，真机上**根本来不及**：从「点错档位」到「意识到点错」
  /// 本身就要一两秒，再抬手去够撤销条，6 秒常常已经过期（实测点的时候
  /// 条已经消失，表现为"点了没反应"）。
  ///
  /// 10 秒是平衡：足够意识到并点中，又不至于长时间占着卡片上方的位置。
  /// 撤销条在倒计时结束后自己消失，不需要用户处理。
  static const _undoWindow = Duration(seconds: 10);

  bool _autoKick = false;

  /// 中断恢复时的进度偏移（v3.15）。
  ///
  /// 恢复出来的队列只含**还没做**的卡，进度条若只用 _index/队列长度
  /// 会显示 0/N，看起来像"进度被重置"。这两个字段把本轮已完成的量
  /// 补回分母分子，显示成「本轮 20 张里做到第 2 张」。
  int _resumedDone = 0;
  int _resumedTotal = 0;

  /// 刚自动接上下一批时的轻提示；只占一行字，不挡答题和评分。
  bool _continuedHint = false;
  Timer? _continueHintTimer;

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
    stopTts();
    _dictationController.dispose();
    _leaseTimer?.cancel();
    _undoTimer?.cancel();
    _continueHintTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    await _loadBatch();
  }

  /// 取一批卡。返回 true 表示拿到了新一批（或恢复了未完成会话）。
  ///
  /// [keepLoadingWhenEmpty]：评完一批后自动续批时如果没卡了，不先闪一下
  /// 「今日队列已清空」，直接交给调用方跳结算页。
  Future<bool> _loadBatch({bool keepLoadingWhenEmpty = false}) async {
    stopTts();
    resetTtsAutoRead();
    _dictationController.clear();
    _dictationCorrect = null;
    _undoTimer?.cancel();
    _continueHintTimer?.cancel();
    if (ref.read(restoreGateProvider)) {
      setState(() {
        _loading = false;
        _error = '正在恢复数据，恢复完成后即可继续复习。';
        _continuedHint = false;
      });
      return false;
    }
    final deck = ref.read(currentDeckProvider);
    if (deck == null) {
      setState(() {
        _loading = false;
        _cards = const [];
        _continuedHint = false;
      });
      return false;
    }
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
      // 先把共享的「选项随机」读出来，避免首帧用默认值渲染后再重排。
      try {
        await ref.read(optionShuffleProvider.future);
      } catch (_) {
        // 设置读不到时按默认开处理，不阻断复习。
      }
      // v3.3 契约 §2.13 决策 A：选父科目时子科目的卡一起进来。
      // v3.8：结束页点「再学 N 张新卡」时，这里取走一次性加量并清零，
      // 所以它只对紧接着的这一批生效，不会因为返回再进而重复。
      final extraNew = ref.read(extraNewRequestProvider.notifier).take();

      // v3.15：优先**接着上次做**。
      //
      // 只要今天还有未完成的会话（切后台、被杀、重启），就恢复它而不是
      // 另开一批——另开会把上一次的预留和队列一起作废，用户等于白做一半。
      //
      // 显式点了「再学 N 张新卡」时不恢复：那是用户明确要开新批的意思。
      if (extraNew == 0) {
        final resume = await repo.resumableSession(
          deckId: deck.id,
          now: now,
          scopeIds: ref.read(cardScopeIdsProvider),
        );
        if (resume != null) {
          final cards = <CardItem>[];
          for (final id in resume.cardIds) {
            final card = await ref.read(cardRepositoryProvider).findCard(id);
            if (card != null) cards.add(card);
          }
          if (!mounted) return false;
          if (cards.isNotEmpty) {
            setState(() {
              _session = SessionStart(
                sessionId: resume.sessionId,
                cardIds: resume.cardIds,
                reservedReview: resume.remaining,
                reservedNew: 0,
                expiresAt: now.add(const Duration(minutes: 5)),
              );
              _cards = cards;
              _index = 0;
              _showAnswer = false;
              _selectedOption = null;
              _dictationController.clear();
              _dictationCorrect = null;
              _loading = false;
              _shownAt = DateTime.now().toUtc();
              // 进度条要把「本轮已经做掉的」算进分母与分子。
              //
              // 光看 _index/_queue.length 会显示 0/18，用户会以为进度被重置了；
              // 实际是「本轮 20 张里已做 2 张，还剩 18」。所以记下偏移量。
              _resumedDone = resume.total - resume.remaining;
              _resumedTotal = resume.total;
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
      }

      final session = await repo.startSession(
        deckId: deck.id,
        now: now,
        scopeIds: ref.read(cardScopeIdsProvider),
        extraNew: extraNew,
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

  /// 结束当前这一批；能取到下一批就直接在当前页续上，取不到才进结算页。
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
        context.go('/session');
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

    // 评分前抓快照：`review_logs` 不存评分前的 stability/difficulty，
    // 一旦 submitReview 跑完这些值就没了，事后无法精确恢复（见 CardSnapshot）。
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
      // 先记下撤销所需的全部信息，再前进一张。
      if (snapshot != null) {
        _armUndo(
          _UndoRecord(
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

  /// 显示撤销条并启动倒计时。
  void _armUndo(_UndoRecord record) {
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
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已撤销，这张卡回到待复习')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('撤销失败：$e')));
    }
  }

  /// V1.1：把当前卡所在笔记埋到明天并跳过本卡（不写复习日志、不消耗名额）。
  Future<void> _buryCurrent() async {
    stopTts();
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
      _dictationController.clear();
      _dictationCorrect = null;
      _shownAt = DateTime.now().toUtc();
    });
    if (_index >= queue.length) {
      await _finishBatchAndContinue(session.sessionId);
    }
  }

  /// 把当前这张卡带进 AI 会话（不打断复习进度）。
  Future<void> _askAi() async {
    stopTts();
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
    stopTts();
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
    cacheTts();
    final t = PaperTheme.of(context);
    final deck = ref.watch(currentDeckProvider);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final reduceMotion = settings?.reducedMotion ?? false;
    final shuffleOptions = ref.watch(optionShuffleProvider).valueOrNull ?? true;
    final currentCard = _index < _queue.length ? _queue[_index] : null;
    final globalMode = settings?.reviewInputMode ?? ReviewInputMode.normal;
    final currentMode = deck?.config.reviewInputMode ?? globalMode;
    final currentDictation = currentCard == null
        ? null
        : dictationForCard(currentCard);
    final hideTopTts = currentMode.usesAudio && currentDictation != null;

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
                        if (currentCard != null && !hideTopTts)
                          TtsSpeakButton(
                            card: currentCard,
                            showAnswer: _showAnswer,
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
                          key: const ValueKey('review-continued-hint'),
                          style: TextStyle(
                            fontSize: 12,
                            color: t.colors.hint,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: _buildBody(
                    t,
                    deck,
                    reduceMotion,
                    shuffleOptions,
                    settings,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    PaperTheme t,
    Deck? deck,
    bool reduceMotion,
    bool shuffleOptions,
    AppSettings? settings,
  ) {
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
                  OutlinedButton.icon(
                    onPressed: () => context.push('/practice'),
                    icon: const Icon(Icons.quiz_outlined, size: 16),
                    label: const Text('去刷题'),
                  ),
                  // v3.0.1 契约 §2.2：复习页空态里加「混合所有科目」入口；
                  // ≥2 个科目有到期卡时才渲染（组件内部判条件）。
                  const MixEntryInline(),
                ],
              ),
      );
    }

    final card = queue[_index];
    final globalMode = settings?.reviewInputMode ?? ReviewInputMode.normal;
    final deckOverride = deck?.config.reviewInputMode;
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
    final maxWidth = MediaQuery.sizeOf(context).width;
    final cardMaxWidth = maxWidth >= 900 ? 800.0 : 600.0;

    // v3.8：整块换成 ReviewStage —— 答题区固定高度、按钮与四档同位、
    // 「第几张」移到卡片外面。外面的 Padding 只负责契约 §3.2 的正文留白。
    // 底部让位：卡片（含后卡）下沿与悬浮导航栏之间留 10dp。
    //
    // 为什么不是直接 10 + navContentBottomInset：那个函数把安全区兜底算进了 30dp，
    // 而导航栏自己的 SafeArea 又吃掉了真实 inset——两者对同一段空间重复预留，
    // 实测多留了 26dp（108px/36dp 的缝）。这里回退这 26，只留 10。
    // 数值是按真机量出来的，换机型/改底栏高度时要重新量（见 docs/V3.8）。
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // v3.17：撤销不再是卡片上方的胶囊条（那会顶动卡片 44dp + 150ms 动画，
              // 对快速刷题的人是干扰）。改成「显示答案」按钮右上角的一行小字，
              // 由共享的 ReviewControls 画（见 review_controls.dart）。
              Expanded(
                child: ReviewStage(
                  ribbon: BookmarkRibbon(
                    starred: card.starred,
                    color: t.colors.accent,
                    onTap: () => _toggleStar(card),
                  ),
                  header: _stageHeader(card, t),
                  content: content,
                  controls: _buildControls(
                    card,
                    reduceMotion,
                    savedMode,
                    dictation,
                    deck,
                    deckOverride,
                    globalMode,
                    settings?.ttsEnabled == true,
                  ),
                  footerHint: _showAnswer ? AppStrings.gradeHint : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 收藏 / 取消收藏（v3.8 契约 §2.16）。
  ///
  /// 只写 cards.starred：不碰 due、不碰 state、不重排队列。
  /// 收藏的意义是「以后还能找回这张」，不是「让它别到期」。
  Future<void> _toggleStar(CardItem card) async {
    final starred = await ref.read(cardRepositoryProvider).toggleStar(card.id);
    if (!mounted) return;
    // 队列里存的是不可变值对象：换掉当前这张，飘带立刻跟着变实/变空。
    setState(() {
      _cards = [
        for (final c in _cards)
          if (c.id == card.id) _copyCardWithStar(c, starred) else c,
      ];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 900),
        content: Text(starred ? '已收藏' : '已取消收藏'),
      ),
    );
  }

  /// 只改 starred 一位，其余原样（CardItem 没有 copyWith）。
  CardItem _copyCardWithStar(CardItem c, bool starred) => CardItem(
    id: c.id,
    noteId: c.noteId,
    deckId: c.deckId,
    ord: c.ord,
    modelType: c.modelType,
    front: c.front,
    back: c.back,
    tags: c.tags,
    state: c.state,
    stepIdx: c.stepIdx,
    stability: c.stability,
    difficulty: c.difficulty,
    due: c.due,
    lastReview: c.lastReview,
    reps: c.reps,
    lapses: c.lapses,
    clozeText: c.clozeText,
    choiceQuestion: c.choiceQuestion,
    choiceOptions: c.choiceOptions,
    choiceAnswer: c.choiceAnswer,
    templateSnapshot: c.templateSnapshot,
    templateValues: c.templateValues,
    buriedUntil: c.buriedUntil,
    leech: c.leech,
    suspended: c.suspended,
    starred: starred,
  );

  /// 卡片顶栏：卡型 / 状态徽标 + 卡型筛选条。
  ///
  /// 排布交给 CardStageHeader 按**实测文字宽**判定（v3.8）：
  /// 优先同一行，放不下才把筛选条整排落到第二行——不再用 420 那个魔法阈值。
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

  /// 选择题：题干 + 可点选项；选中后标出对错并给出建议评分。
  /// 其它卡型沿用原来的「正面 → 显示答案 → 背面」。
  List<Widget> _cardContent(CardItem card, PaperTheme t, bool shuffleOptions) {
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

  /// 当前卡没有可默写的文字答案时，明确提示已退回普通模式，
  /// 而不是把用户留在「输入框消失、显示答案回来」的困惑里。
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

  /// 在复习页快速切换时写入当前科目的覆盖；null = 跟随全局。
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

  /// 底部操作区交给共享组件（v3.8）：单科与混合复习共用同一份，
  /// 改一次两页同时生效。
  Widget _buildControls(
    CardItem card,
    bool reduceMotion,
    ReviewInputMode savedMode,
    DictationContent? dictation,
    Deck? deck,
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
      // 有可撤销的评分时才给：空着 = 不画那个小按钮。
      onUndo: _undo == null ? null : _undoLast,
      globalMode: globalMode,
      deckOverride: deckOverride,
      onModeSelected: (mode) => _setDeckMode(deck, mode),
      onFollowGlobal: () => _setDeckMode(deck, null),
      listeningEnabled: ttsEnabled,
      revealLabel: dictating ? '核对答案' : AppStrings.showAnswer,
      choiceSelectionEnabled: !dictating,
      suggestedGrade: suggested,
    );
  }

  Future<void> _switchSubject(Deck? current) async {
    final tree = ref.read(deckTreeProvider);
    if (tree.decks.isEmpty) return;
    // v3.3：树形弹层，父项「X（全部）」，子项「X › Y」。
    final picked = await showDeckTreePicker(
      context,
      tree: tree,
      selectedId: current?.id,
      title: AppStrings.switchSubject,
    );
    if (picked == null || picked.deckId == null) return;
    await ref.read(settingsProvider.notifier).selectDeck(picked.deckId!);
    if (!mounted) return;
    await _start();
  }
}
