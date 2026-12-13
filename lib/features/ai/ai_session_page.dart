import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_shell.dart' show kNavSideBarBreakpoint;
import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../cards/models.dart';
import 'ai_client.dart';
import 'ai_context.dart';
import 'ai_repository.dart';
import 'ai_secret_store.dart';
import 'ai_session_list.dart';
import 'typing_dots.dart';

/// 会话页常驻列宽度（契约 §3.6 / §7.12）。
///
/// ≥1024dp 时 280dp；641–1023dp 收窄到 200dp（加了全局 rail，再宽就挤消息区）。
const double kAiSessionListWidth = 280;
const double kAiSessionListWidthNarrow = 200;

/// 输入栏底边到底部导航上沿的间距（用户指定的 10px）。
const double kAiComposerBottomGap = 10;

/// /ai/session/:id —— AI 会话页（契约 §3.6）。
///
/// 铺满视口、消息区独立滚动、输入栏贴底；未配置云端时输入禁用。
/// 宽屏可选常驻左侧会话列表，关闭开关或窄屏走抽屉——三处列表同一份实现。
class AiSessionPage extends ConsumerStatefulWidget {
  const AiSessionPage({
    super.key,
    required this.sessionId,
    this.pinnedCardIds = const [],
    this.initialPrompt,
  });

  final int sessionId;

  /// 能力入口带过来的预填提问（只预填输入框，不自动发送）。
  final String? initialPrompt;

  /// 从卡库/复习页/卡片详情「带进会话」的卡（契约 §2.4 AI 区）。
  /// 这些卡无条件进召回，不看关键词是否命中。
  final List<int> pinnedCardIds;

  @override
  ConsumerState<AiSessionPage> createState() => _AiSessionPageState();
}

class _AiSessionPageState extends ConsumerState<AiSessionPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  AiSession? _session;
  List<AiMessage> _messages = const [];
  List<AiMemory> _memories = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  /// 上一次请求被裁掉的消息 id（用于顶部「已省略 N 条」提示）。
  List<int> _trimmedIds = const [];
  AiCloudConfig _config = const AiCloudConfig();

  /// 本会话带入的卡片（显式 pin + 历史消息引用过的），发送时优先召回。
  List<CardItem> _pinnedCards = const [];

  /// 进行中的客户端（用于「停止」）；null 表示没在请求。
  OpenAiCompatibleClient? _inflight;

  /// 失败的那条用户消息，用于「重试」。
  String? _failedText;

  /// 失败那次的用户消息 id。重试时复用它，**不能重插一条**
  /// （否则会话里会出现两条一模一样的提问，历史也会重复带进上下文）。
  int? _failedMessageId;

  /// 宽屏是否常驻会话列表（设置 · AI 的开关，默认开）。
  bool _wideList = true;

  /// 正在等待撤销的删除（v3.0 契约 §2.2）。
  ///
  /// 删除**不在点击时执行**，而是先把它藏起来并起一个 5 秒计时器；
  /// 计时器到点才真正调 repo.deleteMessage。撤销就是把隐藏取消、把计时器停掉。
  /// 这样「撤销」不需要任何恢复逻辑——因为根本没删。
  final Set<int> _pendingDelete = {};
  final Map<int, Timer> _pendingTimers = {};

  /// 长按气泡后处于高亮的那条消息。
  int? _menuMessageId;

  /// 缓存的仓库引用。
  ///
  /// 为什么要有这个字段：dispose() 里**不能**用 ref（Riverpod 会抛
  /// "Using ref when a widget is about to or has been unmounted is unsafe"），
  /// 但退页时又必须把待删消息落实。所以在还能用 ref 的时候先存一份。
  AiRepository? _repo;

  @override
  void initState() {
    super.initState();
    final preset = widget.initialPrompt;
    if (preset != null && preset.trim().isNotEmpty) {
      _input.text = preset;
    }
    _load();
  }

  @override
  void dispose() {
    // 退页时把还在等待的删除立刻落实（与「5 秒到了」一致）。
    _flushPendingDeletes();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 把所有待删消息立即写库（计时器到点、或离开页面时调用）。
  void _flushPendingDeletes() {
    final repo = _repo;
    if (repo == null) return;
    for (final entry in _pendingTimers.entries) {
      entry.value.cancel();
      final id = entry.key;
      _pendingDelete.remove(id);
      // 不 await：离开页面时不能阻塞 dispose。
      unawaited(repo.deleteMessage(id));
    }
    _pendingTimers.clear();
  }

  Future<void> _load() async {
    final repo = ref.read(aiRepositoryProvider);
    // 存一份给 dispose 用（那里已经不能再碰 ref）。
    _repo = repo;
    try {
      final session = await repo.findSession(widget.sessionId);
      final messages = await repo.listMessages(widget.sessionId);
      final memories = await repo.listMemories(sessionId: widget.sessionId);
      final hasKey = await ref.read(aiSecretStoreProvider).hasApiKey();
      // 配置来自 app_settings（厂商/模型/Base URL），密钥只看布尔。
      final config = await ref
          .read(aiCloudConfigStoreProvider)
          .load(hasApiKey: hasKey);
      final wide = await ref
          .read(aiCloudConfigStoreProvider)
          .loadWideSessionList();
      // 带入的卡：显式 pin + 历史消息里引用过的，去重后按 id 取回。
      final pinnedIds = <int>{
        ...widget.pinnedCardIds,
        for (final m in messages) ...m.citedCardIds,
      };
      final pinned = <CardItem>[];
      for (final id in pinnedIds) {
        final card = await ref.read(cardRepositoryProvider).findCard(id);
        if (card != null) pinned.add(card);
      }
      if (!mounted) return;
      setState(() {
        _session = session;
        _messages = messages;
        _memories = memories;
        _config = config;
        _wideList = wide;
        _pinnedCards = pinned;
        _trimmedIds = messages
            .where((m) => m.trimmed)
            .map((m) => m.id)
            .toList();
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
      // 三点气泡可能在同帧后插入，再补一次以露出最新的那一行。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        );
      });
    });
  }

  /// [retryOf] 非空表示这是一次重试：复用那条已落库的用户消息，
  /// 不再插入新行。
  Future<void> _send({int? retryOf}) async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || _session == null) return;
    if (!_config.isReady) {
      _toast(
        _config.hasApiKey
            ? '云端 AI 还没开启：去 设置 · AI 打开开关'
            : '还没开云端 AI：去 设置 · AI 配置',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final repo = ref.read(aiRepositoryProvider);
    // 在 try 外声明：失败时要记下「这次问的是哪一条」，供再次重试复用。
    // 重试分支不会再产生新的 userMsg，所以不能只靠它——否则第二次重试
    // 会拿不到 id，又插一条重复消息（真机复现过）。
    int? sentMessageId;
    try {
      // 1) 先把用户消息落库（本地永不动数据）。
      //    重试时**复用**上次落库的那条，不再插一条重复的提问。
      final AiMessage sent;
      if (retryOf != null) {
        sent = _messages.firstWhere(
          (m) => m.id == retryOf,
          orElse: () => throw StateError('重试目标消息已不存在'),
        );
        sentMessageId = sent.id;
        // 这条提问已经在上一次落库并显示在会话里了，输入框就不该再留着它，
        // 否则用户会以为「还要再发一次」，一按就多插一条（真机复现过）。
        _input.clear();
      } else {
        sent = await repo.appendMessage(
          sessionId: widget.sessionId,
          role: AiRole.user,
          content: text,
        );
        sentMessageId = sent.id;
        _input.clear();
        // _sending 已为 true，列表会多出三点气泡，滚动要把它露出来。
        setState(() => _messages = [..._messages, sent]);
        _scrollToBottom();
      }

      // 2) 本地检索召回（ADR-001 B）：带进来的卡优先，再按关键词/标签命中。
      final recalled = await ref
          .read(aiRecallServiceProvider)
          .recall(
            // 召回只在当前科目里找；没有科目时只带 pin 的卡。
            deckId: ref.read(currentDeckProvider)?.id ?? 0,
            query: text,
            pinnedCardIds: _pinnedCards.map((c) => c.id).toList(),
          );

      // 3) 按预算组装上下文（ADR-001 A）。
      final plan = planAiContext(
        sessionPrompt: _session!.prompt,
        memories: _memories,
        recalledCards: [for (final r in recalled) r.line],
        // 本次提问本身不进历史段：它由 AiChatRequest.userMessage 单独带上。
        messages: _messages.where((m) => m.id != sent.id).toList(),
      );
      if (plan.trimmedMessageIds.isNotEmpty) {
        await repo.markTrimmed(plan.trimmedMessageIds);
        setState(() => _trimmedIds = plan.trimmedMessageIds);
      }

      // 4) 调云端。
      final key = await ref.read(aiSecretStoreProvider).readApiKey();
      final client = OpenAiCompatibleClient(baseUrl: _config.effectiveBaseUrl);
      // 记下这次请求，供「停止」中断。
      setState(() => _inflight = client);
      final reply = await client.complete(
        AiChatRequest(
          plan: plan,
          userMessage: text,
          model: _session!.model.isNotEmpty
              ? _session!.model
              : _config.effectiveModel,
        ),
        apiKey: key ?? '',
      );

      // 5) AI 回复也落库，并记住这次用到的召回卡（下次仍能带上）。
      final aiMsg = await repo.appendMessage(
        sessionId: widget.sessionId,
        role: AiRole.assistant,
        content: reply,
        citedCardIds: [for (final r in recalled) r.cardId],
      );
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, aiMsg];
        _sending = false;
        _inflight = null;
        _failedText = null;
        _failedMessageId = null;
      });
      _scrollToBottom();
    } on AiClientCancelled {
      // 用户主动停止：不显示成错误，也不留可重试的失败态。
      if (!mounted) return;
      setState(() {
        _sending = false;
        _inflight = null;
        _failedText = null;
        _failedMessageId = null;
      });
      _toast('已停止');
    } on AiClientError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _sending = false;
        _inflight = null;
        _failedText = text;
        _failedMessageId = sentMessageId;
      });
    } on AiSecretError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _sending = false;
        _inflight = null;
        _failedText = text;
        _failedMessageId = sentMessageId;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '发送失败（${e.runtimeType}）';
        _sending = false;
        _inflight = null;
        _failedText = text;
        _failedMessageId = sentMessageId;
      });
    }
  }

  /// 停止进行中的请求（客户端关闭连接，进行中的请求立刻结束）。
  void _stopSending() {
    _inflight?.cancel();
  }

  /// 重试上一次失败的问题。
  ///
  /// 原文已经作为用户消息落过库了，所以**不再插一条**：
  /// 把它填回输入框、带上它的 id 重发，直接走「同一条消息再来一次」。
  void _retry() {
    final text = _failedText;
    if (text == null) return;
    final messageId = _failedMessageId;
    setState(() {
      _input.text = text;
      _error = null;
      _failedText = null;
      _failedMessageId = null;
    });
    _send(retryOf: messageId);
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    if (_loading) {
      return Scaffold(
        backgroundColor: t.colors.bg,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      backgroundColor: t.colors.bg,
      // 契约 §7.13：铺满视口、输入栏贴底、与底栏有意重叠 5。
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            bottom: false,
            child: Builder(
              builder: (context) {
                // 契约 §3.6 按**窗口宽**分档（不是扣掉侧栏后的可用宽）：
                //   ≥1024 → 常驻 280dp；768–1023（平板档）→ 收窄到 200dp；
                //   更窄或开关关掉 → 一律走抽屉。
                final width = MediaQuery.sizeOf(context).width;
                final docked = _wideList && width >= 768;
                final columnWidth = width >= kNavSideBarBreakpoint
                    ? kAiSessionListWidth
                    : kAiSessionListWidthNarrow;
                return Row(
                  children: [
                    if (docked) ...[
                      SizedBox(
                        width: columnWidth,
                        child: _dockedColumn(t, dense: width < 960),
                      ),
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: t.colors.border,
                      ),
                    ],
                    Expanded(child: _conversation(t)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// ≥1024 常驻列（契约 §7.12）：换会话就是换会话页，点一条直接跳。
  Widget _dockedColumn(PaperTheme t, {required bool dense}) {
    return Container(
      color: t.colors.surface2,
      child: AiSessionListPanel(
        activeSessionId: widget.sessionId,
        dense: dense,
        onOpen: (session) {
          if (session.id == widget.sessionId) return;
          context.push('/ai/session/${session.id}');
        },
      ),
    );
  }

  /// 消息区 + 输入栏（窄屏整页，宽屏是右侧那一列）。
  Widget _conversation(PaperTheme t) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
        child: Column(
          children: [
            _header(t),
            if (_pinnedCards.isNotEmpty) _pinnedStrip(t),
            if (_trimmedIds.isNotEmpty) _trimBanner(t),
            Expanded(
              child: _messages.isEmpty
                  ? _emptyState(t)
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      // 生成中多一行：AI 正在回答的三点气泡。
                      itemCount: _messages.length + (_sending ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i >= _messages.length) {
                          return _typingBubble(t);
                        }
                        return _bubble(t, _messages[i]);
                      },
                    ),
            ),
            if (_error != null) _errorBar(t),
            _composer(t),
          ],
        ),
      ),
    );
  }

  Widget _header(PaperTheme t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            onPressed: () => context.pop(),
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            color: t.colors.text2,
          ),
          // 窄屏 / 关掉常驻时的入口：抽屉里的会话列表。
          IconButton(
            tooltip: '会话列表',
            onPressed: _openSessionsSheet,
            icon: const Icon(Icons.menu, size: 20),
            color: t.colors.text2,
          ),
          Expanded(
            child: Text(
              _session?.title ?? '会话',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: '会话设置',
            onPressed: _openSettingsSheet,
            icon: const Icon(Icons.settings_outlined, size: 20),
            color: t.colors.text2,
          ),
        ],
      ),
    );
  }

  /// 抽屉：常驻关闭后任何宽度都用它（契约 §3.6）。
  Future<void> _openSessionsSheet() async {
    await showAiSessionsSheet(context, activeSessionId: widget.sessionId);
    if (!mounted) return;
    // 抽屉里可能删了会话或新建过；重开抽屉会重新取数，这里只刷新开关状态。
    final wide = await ref
        .read(aiCloudConfigStoreProvider)
        .loadWideSessionList();
    if (!mounted || wide == _wideList) return;
    setState(() => _wideList = wide);
  }

  /// 带进来的卡：明确显示「这次提问会带上哪几张」，可一键移除。
  Widget _pinnedStrip(PaperTheme t) {
    return Container(
      width: double.infinity,
      color: t.colors.accentSoft,
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: [
          Icon(Icons.attach_file, size: 14, color: t.colors.accentStrong),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '本次带上 ${_pinnedCards.length} 张卡：'
              '${_pinnedCards.map((c) => _shortFront(c)).join("、")}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: t.colors.accentStrong),
            ),
          ),
          IconButton(
            tooltip: '不带卡',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _pinnedCards = const []),
            icon: Icon(Icons.close, size: 16, color: t.colors.accentStrong),
          ),
        ],
      ),
    );
  }

  String _shortFront(CardItem c) {
    final raw = c.front.isNotEmpty
        ? c.front
        : (c.isChoice ? c.choiceQuestion : c.clozeText);
    final flat = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    return flat.length <= 12 ? flat : '${flat.substring(0, 12)}…';
  }

  /// ADR-001 §3：裁剪必须可见。
  Widget _trimBanner(PaperTheme t) {
    return Container(
      width: double.infinity,
      color: t.colors.surface2,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(
        '已省略 ${_trimmedIds.length} 条较早消息 · 本地仍保留全文',
        style: TextStyle(fontSize: 11, color: t.colors.hint),
      ),
    );
  }

  Widget _emptyState(PaperTheme t) {
    return Center(
      child: Text(
        _config.hasApiKey ? '问点什么吧' : '还没配置云端 AI，先去 设置 · AI',
        style: TextStyle(fontSize: 13, color: t.colors.hint),
      ),
    );
  }

  Widget _bubble(PaperTheme t, AiMessage m) {
    final isUser = m.role == AiRole.user;
    final pending = _pendingDelete.contains(m.id);
    final active = _menuMessageId == m.id;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      // 长按不是唯一入口：气泡本身可聚焦，Enter 打开同一菜单（无障碍要求）。
      child: Semantics(
        onLongPressHint: '长按可复制或删除这条消息',
        child: GestureDetector(
          onLongPress: () => _showMessageMenu(m),
          onTap: () => _showMessageMenu(m),
          child: AnimatedOpacity(
            // 待删的消息先变半透明：用户看得见「它要没了」，也能点撤销捞回来。
            opacity: pending ? 0.35 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              constraints: const BoxConstraints(maxWidth: 560),
              decoration: BoxDecoration(
                color: isUser ? t.colors.bubbleUserBg : t.colors.bubbleAiBg,
                borderRadius: BorderRadius.circular(t.radii.md),
                border: Border.all(
                  color: active
                      ? t.colors.accent
                      : (isUser ? Colors.transparent : t.colors.bubbleAiBorder),
                  width: active ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.content,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.65,
                      color: isUser ? t.colors.bubbleUserFg : t.colors.text,
                    ),
                  ),
                  if (!isUser) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _miniAction(t, '复制', () => _copy(m.content)),
                        const SizedBox(width: 12),
                        _miniAction(t, '存为卡', () => _saveAsDraft(m)),
                        const SizedBox(width: 12),
                        // 契约 §3.6：AI 可建议「把这条记下来吗？」——就在消息流里问。
                        _miniAction(t, '记下来', () => _remember(m)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// AI 正在回答：左侧 AI 气泡里放三点动画。
  Widget _typingBubble(PaperTheme t) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        label: 'AI 正在回答',
        container: true,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: t.colors.bubbleAiBg,
            borderRadius: BorderRadius.circular(t.radii.md),
            border: Border.all(color: t.colors.bubbleAiBorder),
          ),
          child: const TypingDots(),
        ),
      ),
    );
  }

  Widget _miniAction(PaperTheme t, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: t.colors.accentStrong),
      ),
    );
  }

  /// 长按气泡：浮出「复制 / 删除这条」。
  ///
  /// 无障碍：长按不是唯一路径——气泡在选中态时会显示同样的两个动作，
  /// 读屏用户可以聚焦到它们（契约 §2.2 要求有非手势路径）。
  Future<void> _showMessageMenu(AiMessage m) async {
    final isUser = m.role == AiRole.user;
    setState(() => _menuMessageId = m.id);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final t = PaperTheme.of(sheetContext);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(t.radii.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _sheetAction(
                    t,
                    '复制',
                    () => Navigator.pop(sheetContext, 'copy'),
                  ),
                  Divider(height: 1, color: t.colors.border),
                  _sheetAction(
                    t,
                    '删除这条',
                    () => Navigator.pop(sheetContext, 'delete'),
                    danger: true,
                  ),
                  Divider(height: 1, color: t.colors.border),
                  _sheetAction(t, '取消', () => Navigator.pop(sheetContext)),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    setState(() => _menuMessageId = null);
    if (action == 'copy') _copy(m.content);
    if (action == 'delete') await _confirmDeleteMessage(m, isUser: isUser);
  }

  Widget _sheetAction(
    PaperTheme t,
    String label,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        color: t.colors.surface,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: danger ? t.colors.danger : t.colors.text,
          ),
        ),
      ),
    );
  }

  /// 删除一条消息。删的是**用户消息**时，问一句「它的回复要一起删吗」。
  Future<void> _confirmDeleteMessage(
    AiMessage m, {
    required bool isUser,
  }) async {
    var deleteReply = false;
    if (isUser) {
      // 找出紧跟在它后面的一条 AI 回复。
      final idx = _messages.indexWhere((e) => e.id == m.id);
      final hasReply =
          idx >= 0 &&
          idx + 1 < _messages.length &&
          _messages[idx + 1].role == AiRole.assistant;
      if (hasReply) {
        final choice = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('删除这条提问？'),
            content: const Text('它后面的那条回答要一起删吗？留着会断上下文。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('只删提问'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('一起删'),
              ),
            ],
          ),
        );
        if (choice == null) return;
        deleteReply = choice;
      }
    }
    if (!mounted) return;
    _scheduleDelete(m, alsoNext: deleteReply);
  }

  /// 把消息藏起来并起 5 秒计时器；到点才真删。撤销 = 取消计时器。
  void _scheduleDelete(AiMessage m, {bool alsoNext = false}) {
    final targets = <AiMessage>[m];
    if (alsoNext) {
      final idx = _messages.indexWhere((e) => e.id == m.id);
      if (idx >= 0 && idx + 1 < _messages.length) {
        targets.add(_messages[idx + 1]);
      }
    }
    setState(() {
      for (final target in targets) {
        _pendingDelete.add(target.id);
      }
    });

    final id = m.id;
    final batchIds = {for (final target in targets) target.id};
    _pendingTimers[id] = Timer(const Duration(seconds: 5), () {
      _commitDelete(targets);
    });

    // 「一起删」的那条与主消息共用一个计时器与一个撤销按钮，
    // 撤销时按整批恢复——否则会出现只恢复一半的中间态。
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已删除 ${targets.length} 条消息'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () => _undoDelete(id, batchIds),
        ),
      ),
    );
  }

  /// 撤销**这一批**删除。
  ///
  /// 只清掉本批的 id：之前这里写成了 `_pendingDelete.clear()`，
  /// 会把其它批次正在等待的消息一起恢复，导致那条消息的计时器还在跑、
  /// 但视觉上已经「撤销」了——删是照删的，界面却骗人。
  void _undoDelete(int id, Set<int> batchIds) {
    _pendingTimers.remove(id)?.cancel();
    setState(() {
      _pendingDelete.removeAll(batchIds);
    });
  }

  Future<void> _commitDelete(List<AiMessage> targets) async {
    // 计时器可能在页面销毁后才到点，那时 ref 已不可用；用缓存的引用。
    final repo = _repo;
    if (repo == null) return;
    for (final target in targets) {
      _pendingTimers.remove(target.id)?.cancel();
      await repo.deleteMessage(target.id);
    }
    if (!mounted) return;
    setState(() {
      _pendingDelete.clear();
      _messages = [
        for (final m in _messages)
          if (!targets.any((x) => x.id == m.id)) m,
      ];
    });
  }

  void _copy(String text) {
    // 复制走剪贴板；不引额外依赖，用系统 Clipboard。
    Clipboard.setData(ClipboardData(text: text));
    _toast('已复制');
  }

  /// 「记下来」：把这条 AI 回复记成**本会话**记忆（契约 §3.6 记忆定位）。
  ///
  /// 先问一句（内嵌确认卡），确认后才写库；设置里可关掉这个反问。
  Future<void> _remember(AiMessage m) async {
    final ask = !await ref
        .read(aiCloudConfigStoreProvider)
        .loadRememberMemoryByDefault();
    if (ask) {
      if (!mounted) return;
      final ok = await showRememberMemoryDialog(context, content: m.content);
      if (!ok) return;
    }
    final repo = ref.read(aiRepositoryProvider);
    await repo.addMemory(
      scope: AiMemoryScope.session,
      sessionId: widget.sessionId,
      title: _firstLine(m.content),
      content: m.content,
    );
    final memories = await repo.listMemories(sessionId: widget.sessionId);
    if (!mounted) return;
    setState(() => _memories = memories);
    _toast('已记住 · 以后的提问会带上');
  }

  /// 「存为卡」按卡型挑选：带回的是填空卡就存填空草稿，选择题同理。
  /// 没有带卡时退回正反面草稿，内容用 AI 回复的第一段做正面。
  Future<void> _saveAsDraft(AiMessage m) async {
    final repo = ref.read(aiRepositoryProvider);
    final deckId = ref.read(currentDeckProvider)?.id;
    final pinned = _pinnedCards.length == 1 ? _pinnedCards.first : null;

    if (pinned != null && pinned.modelType == NoteModelType.cloze) {
      await repo.addDraft(
        front: _firstLine(m.content),
        back: m.content,
        sessionId: widget.sessionId,
        messageId: m.id,
        deckId: deckId,
        modelType: NoteModelType.cloze,
        fields: {'text': _firstLine(m.content)},
      );
      _toast('已存为填空草稿（入库前可再编辑）');
      return;
    }

    if (pinned != null && pinned.isChoice) {
      final lines = m.content
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      // 从回复里找 A. B. C. … 形式的选项；找不到就只存题干（用户在草稿页补）。
      final optionPattern = RegExp(r'^[A-D][\.、)]\s*');
      final optionLines = lines.where(optionPattern.hasMatch).toList();
      if (optionLines.length >= 2) {
        final options = [
          for (final line in optionLines) line.replaceFirst(optionPattern, ''),
        ];
        await repo.addDraft(
          front: lines.first,
          back: m.content,
          sessionId: widget.sessionId,
          messageId: m.id,
          deckId: deckId,
          modelType: NoteModelType.choice,
          fields: {'question': lines.first, 'options': options, 'answer': 0},
        );
        _toast('已存为选择题草稿（正确项默认 A，请核对）');
        return;
      }
    }

    await repo.addDraft(
      front: _firstLine(m.content),
      back: m.content,
      sessionId: widget.sessionId,
      messageId: m.id,
      deckId: deckId,
    );
    _toast('已存入草稿箱');
  }

  String _firstLine(String text) {
    final line = text
        .split('\n')
        .firstWhere((l) => l.trim().isNotEmpty, orElse: () => text);
    return line.length > 60 ? '${line.substring(0, 60)}…' : line;
  }

  Widget _errorBar(PaperTheme t) {
    return Container(
      width: double.infinity,
      color: t.colors.danger.withValues(alpha: 0.10),
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _error!,
              style: TextStyle(fontSize: 12, color: t.colors.danger),
            ),
          ),
          if (_failedText != null)
            TextButton(
              onPressed: _sending ? null : _retry,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: t.colors.danger,
              ),
              child: const Text('重试', style: TextStyle(fontSize: 12)),
            ),
          IconButton(
            tooltip: '关闭提示',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _error = null;
              _failedText = null;
            }),
            icon: Icon(Icons.close, size: 16, color: t.colors.danger),
          ),
        ],
      ),
    );
  }

  /// 输入栏：透明底、无上边框（契约 §7.14）；未配置时禁用并提示。
  Widget _composer(PaperTheme t) {
    final enabled = _config.isReady && !_sending;
    return Padding(
      // 底部导航现在在会话页**可见**，内容不再压在它后面：
      // 输入框底边到底栏上沿固定留 10（用户要求）。
      padding: const EdgeInsets.fromLTRB(12, 6, 12, kAiComposerBottomGap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              enabled: enabled,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: enabled ? '问点什么…' : '未配置云端 AI',
                filled: true,
                fillColor: t.colors.surface,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(t.radii.md),
                  borderSide: BorderSide(color: t.colors.border),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 44,
            width: 44,
            child: IconButton.filled(
              onPressed: _sending ? _stopSending : (enabled ? _send : null),
              style: IconButton.styleFrom(
                // 生成中用中性色，和「发送」在视觉上区分。
                backgroundColor: _sending ? t.colors.surface2 : t.colors.accent,
                foregroundColor: _sending ? t.colors.text2 : t.colors.onAccent,
                disabledBackgroundColor: t.colors.surface2,
              ),
              // 生成中：同一个按钮变成「停止」，避免另加一个按钮挤占输入区。
              icon: _sending
                  ? const Icon(Icons.stop_rounded, size: 20)
                  : const Icon(Icons.arrow_upward, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  /// 会话设置抽屉（契约 §3.6 / §8.1：要做真的，不是 toast）。
  Future<void> _openSettingsSheet() async {
    final t = PaperTheme.of(context);
    final promptController = TextEditingController(
      text: _session?.prompt ?? '',
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: t.colors.surface,
      builder: (context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).pop(),
        },
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      '会话设置',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: promptController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: '本次提示词',
                        hintText: '这个会话专用的角色设定',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _sessionMemories(t),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('会话类型', style: TextStyle(fontSize: 13)),
                        ),
                        SegmentedButton<AiSessionKind>(
                          segments: const [
                            ButtonSegment(
                              value: AiSessionKind.oneShot,
                              label: Text('一次性'),
                            ),
                            ButtonSegment(
                              value: AiSessionKind.thread,
                              label: Text('持续'),
                            ),
                          ],
                          selected: {_session?.kind ?? AiSessionKind.thread},
                          onSelectionChanged: (value) async {
                            final next = value.first;
                            if (next == _session?.kind) return;
                            final ok = await _confirmDiscard();
                            if (!ok || !mounted) return;
                            final updated = _session!.copyWith(kind: next);
                            await ref
                                .read(aiRepositoryProvider)
                                .updateSession(updated);
                            setState(() => _session = updated);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_outline, size: 20),
                    title: const Text('清空本会话消息'),
                    onTap: () async {
                      Navigator.pop(context);
                      await _clearMessages();
                    },
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          final navigator = Navigator.of(context);
                          final updated = _session!.copyWith(
                            prompt: promptController.text,
                          );
                          await ref
                              .read(aiRepositoryProvider)
                              .updateSession(updated);
                          if (!mounted) return;
                          setState(() => _session = updated);
                          navigator.pop();
                        },
                        child: const Text('保存'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    promptController.dispose();
  }

  /// 会话记忆：本会话专属，可编辑标题/内容、开关、删除（契约 §3.6）。
  Widget _sessionMemories(PaperTheme t) {
    final sessionMemories = _memories
        .where((m) => m.scope == AiMemoryScope.session)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
          child: Text(
            '会话记忆（本会话专属，与全局记忆独立）',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ),
        if (sessionMemories.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text(
              '还没有。在消息下点「记下来」即可添加。',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
          ),
        for (final m in sessionMemories)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            title: Text(m.title, style: const TextStyle(fontSize: 13)),
            subtitle: Text(
              m.content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: m.enabled,
                  onChanged: (v) async {
                    await ref
                        .read(aiRepositoryProvider)
                        .updateMemory(
                          AiMemory(
                            id: m.id,
                            scope: m.scope,
                            sessionId: m.sessionId,
                            title: m.title,
                            content: m.content,
                            enabled: v,
                            createdAt: m.createdAt,
                            updatedAt: m.updatedAt,
                          ),
                        );
                    await _refreshMemories();
                  },
                ),
                IconButton(
                  tooltip: '删除这条记忆',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    await ref.read(aiRepositoryProvider).deleteMemory(m.id);
                    await _refreshMemories();
                  },
                  icon: Icon(Icons.close, size: 16, color: t.colors.text3),
                ),
              ],
            ),
            onTap: () => _editMemory(m),
          ),
      ],
    );
  }

  Future<void> _refreshMemories() async {
    final memories = await ref
        .read(aiRepositoryProvider)
        .listMemories(sessionId: widget.sessionId);
    if (!mounted) return;
    setState(() => _memories = memories);
  }

  /// 编辑一条会话记忆（标题 + 内容）。
  Future<void> _editMemory(AiMemory memory) async {
    final titleController = TextEditingController(text: memory.title);
    final contentController = TextEditingController(text: memory.content);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('编辑记忆'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: '标题', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: contentController,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(labelText: '内容', isDense: true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(aiRepositoryProvider)
          .updateMemory(
            AiMemory(
              id: memory.id,
              scope: memory.scope,
              sessionId: memory.sessionId,
              title: titleController.text.trim().isEmpty
                  ? memory.title
                  : titleController.text.trim(),
              content: contentController.text.trim(),
              enabled: memory.enabled,
              createdAt: memory.createdAt,
              updatedAt: memory.updatedAt,
            ),
          );
      await _refreshMemories();
    }
    titleController.dispose();
    contentController.dispose();
  }

  Future<bool> _confirmDiscard() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('切换会话类型？'),
        content: const Text('一次性提问不收历史；切过去会丢弃当前上下文。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('切换'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _clearMessages() async {
    final first = _messages.isEmpty ? null : _messages.first.id;
    if (first == null) return;
    await ref
        .read(aiRepositoryProvider)
        .deleteMessagesFrom(widget.sessionId, messageId: first);
    if (!mounted) return;
    setState(() {
      _messages = const [];
      _trimmedIds = const [];
    });
  }
}
