import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_repository.dart';
import 'ai_client.dart';
import 'ai_secret_store.dart';
import 'prompt_store.dart';

import 'package:paper_space/core/widgets/native_text_field.dart';

/// /settings/ai —— 设置 · AI（契约 §3.8）。
///
/// 五块：本地模型 → 云端 AI → 会话列表 → 默认设置（全局记忆 + 清空会话）
/// → 默认提示词（各 AI 入口的预填文本，可改可恢复）。
class AiSettingsPage extends ConsumerStatefulWidget {
  const AiSettingsPage({super.key});

  @override
  ConsumerState<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends ConsumerState<AiSettingsPage> {
  final _model = TextEditingController();
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();

  /// 厂商是**选择项**，不是文本框（GPT / Claude 已不再提供）。
  AiProvider _provider = AiProvider.deepseek;
  bool _hasKey = false;
  bool _enabled = false;
  bool _wideSessionList = true;

  /// 「把这条记下来吗？」是否默认就记（契约 §3.6）。
  bool _rememberMemory = true;
  bool _globalMemoryEnabled = true;
  List<AiMemory> _memories = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _model.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final hasKey = await ref.read(aiSecretStoreProvider).hasApiKey();
    final config =
        await ref.read(aiCloudConfigStoreProvider).load(hasApiKey: hasKey);
    final memories = await ref.read(aiRepositoryProvider).listMemories();
    // 界面偏好（与云端配置无关）：会话列表常驻、记忆默认就记。
    final store = ref.read(aiCloudConfigStoreProvider);
    final wide = await store.loadWideSessionList();
    final remember = await store.loadRememberMemoryByDefault();
    if (!mounted) return;
    setState(() {
      _hasKey = hasKey;
      _wideSessionList = wide;
      _rememberMemory = remember;
      _enabled = config.enabled;
      _provider = config.provider;
      _model.text = config.effectiveModel;
      _baseUrl.text = config.effectiveBaseUrl;
      _memories = memories;
      _loading = false;
    });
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
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              children: [
                PageHeader(
                  title: '设置 · AI',
                  subtitle: '本地优先；云端是自选',
                  actions: [
                    IconButton(
                      tooltip: '刷新',
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                Expanded(
                  child: ContentWidth(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: [
                        _localModelBlock(t),
                        const SizedBox(height: 12),
                        _cloudBlock(t),
                        const SizedBox(height: 12),
                        _sessionListBlock(t),
                        const SizedBox(height: 12),
                        _defaultsBlock(t),
                        const SizedBox(height: 12),
                        _promptBlock(t),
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

  Widget _sectionTitle(PaperTheme t, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.colors.text2,
          ),
        ),
      );

  /// ① 本地模型。
  Widget _localModelBlock(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(t, '本地模型'),
          Row(
            children: [
              Icon(Icons.check_circle, size: 16, color: t.colors.success),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'bge-small-zh-v1.5',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              Text(
                '已就绪',
                style: TextStyle(fontSize: 11, color: t.colors.success),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '向量检索已启用（bge-small-zh int8，本地运行，不联网）。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.check_circle, size: 16, color: t.colors.success),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('PP-OCRv6_small', style: TextStyle(fontSize: 13)),
              ),
              Text(
                '已就绪',
                style: TextStyle(fontSize: 11, color: t.colors.success),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '本地 OCR 已启用（PP-OCRv6 small int8，不联网）。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
        ],
      ),
    );
  }

  /// ② 云端 AI。
  Widget _cloudBlock(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(t, '云端 AI'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用云端 AI', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              '默认关闭；开启前会提示隐私影响',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
            value: _enabled,
            onChanged: (value) async {
              if (value && !_enabled) {
                final ok = await _confirmPrivacy();
                if (!ok) return;
              }
              setState(() => _enabled = value);
              await _persistConfig();
            },
          ),
          const SizedBox(height: 8),
          // 厂商是选项，模型名是输入框：两件事分开（GPT / Claude 不再提供）。
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '厂商',
              style: TextStyle(fontSize: 12, color: t.colors.text2),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<AiProvider>(
              segments: [
                for (final p in AiProvider.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_provider},
              showSelectedIcon: false,
              onSelectionChanged: (value) {
                final next = value.first;
                if (next == _provider) return;
                setState(() {
                  _provider = next;
                  // 换厂商就把模型与地址填成该厂商的预设，用户仍可改。
                  _model.text = next.defaultModel;
                  _baseUrl.text = next.defaultBaseUrl;
                });
              },
            ),
          ),
          const SizedBox(height: 12),
          // 契约 §7.16：必须有独立的「模型名」输入框。
          NativeTextField(
            controller: _model,
            decoration: InputDecoration(
              labelText: '模型名',
              hintText: _provider == AiProvider.custom
                  ? '例如 your-model-name'
                  : '默认 ${_provider.defaultModel}',
              helperText: _provider == AiProvider.deepseek
                  ? '${modelDisplayName(_model.text)} · 可改成 deepseek-v4-pro'
                  : null,
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          NativeTextField(
            controller: _baseUrl,
            decoration: InputDecoration(
              labelText: 'Base URL',
              hintText: _provider == AiProvider.custom
                  ? 'https://api.example.com/v1'
                  : _provider.defaultBaseUrl,
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          NativeTextField(
            controller: _apiKey,
            native: false,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'API Key',
              hintText: _hasKey ? '已保存（重新填写可覆盖）' : '未保存',
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.lock_outline, size: 14, color: t.colors.hint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '密钥只加密保存在本机（AES-GCM + Keystore），不会上传也不会进备份。',
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // 两个按钮并排：用 Expanded 均分会在窄屏把「清除密钥」挤成两行并裁掉
          // 底部（真机 1080dp/3x 下抓到），改成定宽 + 主按钮占满剩余。
          Row(
            children: [
              SizedBox(
                width: 108,
                child: OutlinedButton(
                  onPressed: _hasKey ? _clearKey : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                  child: const Text(
                    '清除密钥',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _saveCloud,
                  child: const Text('保存配置'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmPrivacy() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('开启云端 AI？'),
        content: const Text(
          '开启后，你发送的卡片与笔记文本会传到第三方模型服务。'
          '密钥只加密保存在本机，不会上传。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _saveCloud() async {
    final effectiveBase = _baseUrl.text.trim().isEmpty
        ? _provider.defaultBaseUrl
        : _baseUrl.text.trim();
    final baseError = aiBaseUrlValidationError(effectiveBase);
    if (baseError != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(baseError)));
      return;
    }
    final key = _apiKey.text.trim();
    if (key.isNotEmpty) {
      await ref.read(aiSecretStoreProvider).saveApiKey(key);
      if (!mounted) return;
      // 只填 Key 不打开总开关是最容易卡住的一步；保存时直接询问是否启用。
      if (!_enabled) {
        final enable = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('同时启用云端 AI？'),
            content: const Text(
              'API Key 已保存。是否同时打开「启用云端 AI」？\n\n'
              '开启后，题目、参考答案、评分要点与你的答案会发送到第三方模型服务；'
              '密钥只加密保存在本机。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('暂不启用'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('启用'),
              ),
            ],
          ),
        );
        if (enable == true && mounted) {
          setState(() => _enabled = true);
        }
      }
    }
    await _persistConfig();
    _apiKey.clear();
    await _load();
    if (!mounted) return;
    // 「有密钥但总开关是关的」是最容易卡住的一步：用户以为配好了，
    // 结果会话页输入框禁用（真机实测卡在这里）。这里明确说出来。
    final warnToggle = !_enabled && _hasKey;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          warnToggle ? '已保存（密钥已加密）· 别忘了打开上面的「启用云端 AI」' : '已保存（密钥已加密）',
        ),
        duration: Duration(seconds: warnToggle ? 5 : 3),
      ),
    );
  }

  /// 把厂商 / 模型 / Base URL / 开关写进 app_settings（密钥仍单独存）。
  Future<void> _persistConfig() async {
    await ref.read(aiCloudConfigStoreProvider).save(
          AiCloudConfig(
            enabled: _enabled,
            provider: _provider,
            model: _model.text.trim(),
            baseUrl: _baseUrl.text.trim(),
          ),
        );
  }

  Future<void> _clearKey() async {
    await ref.read(aiSecretStoreProvider).clearApiKey();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('密钥已清除')));
  }

  /// ③ 会话列表。
  Widget _sessionListBlock(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(t, '会话列表'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('宽屏常驻会话列表', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              '≥1024dp 时左侧常驻；关闭后任何宽度都用抽屉',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
            value: _wideSessionList,
            onChanged: (value) async {
              // 落库，否则关掉开关后进会话页又变回常驻（只 setState 是假开关）。
              setState(() => _wideSessionList = value);
              await ref
                  .read(aiCloudConfigStoreProvider)
                  .saveWideSessionList(value);
            },
          ),
          const Divider(height: 20),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('默认记住「这条」', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              'AI 建议记一条时直接记；关闭后每次都要你确认',
              style: TextStyle(fontSize: 11, color: t.colors.hint),
            ),
            value: _rememberMemory,
            onChanged: (value) async {
              setState(() => _rememberMemory = value);
              await ref
                  .read(aiCloudConfigStoreProvider)
                  .saveRememberMemoryByDefault(value);
            },
          ),
        ],
      ),
    );
  }

  /// ④ 默认设置：全局记忆（总开关在条目**之前**，契约 §7.15）+ 清空会话。
  /// ⑤ 默认提示词：每个 AI 入口的预填文本都可改。
  ///
  /// 为什么值得做成设置项：这些提示词决定了 AI 的输出形态，
  /// 不同人的问法差别很大（有人要简短，有人要详细），写死等于替用户做了决定。
  Widget _promptBlock(PaperTheme t) {
    final store = ref.watch(promptStoreProvider);
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(t, '默认提示词'),
          Text(
            '这些是各入口预填给 AI 的话，可以按自己的习惯改。点「恢复默认」还原。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
          const SizedBox(height: 8),
          for (final id in PromptStore.defaults.keys)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                PromptStore.labels[id] ?? id,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: FutureBuilder<String>(
                future: store.load(id),
                builder: (context, snapshot) {
                  final text = snapshot.data ?? PromptStore.defaults[id] ?? '';
                  final custom = text != PromptStore.defaults[id];
                  return Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: custom ? t.colors.accentStrong : t.colors.hint,
                    ),
                  );
                },
              ),
              trailing: const Icon(Icons.edit_outlined, size: 16),
              onTap: () => _editPrompt(id),
            ),
        ],
      ),
    );
  }

  Future<void> _editPrompt(String id) async {
    final store = ref.read(promptStoreProvider);
    final current = await store.load(id);
    if (!mounted) return;
    final controller = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(PromptStore.labels[id] ?? id),
        content: NativeTextField(
          controller: controller,
          maxLines: 6,
          minLines: 3,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '留空即恢复默认',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, '__reset__'),
            child: const Text('恢复默认'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    if (result == '__reset__') {
      await store.save(id, '');
    } else {
      await store.save(id, result);
    }
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已保存提示词')));
  }

  Widget _defaultsBlock(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(t, '默认设置'),
          Text(
            '全局记忆默认随每次提问一起发送；关闭后下面的条目都不发送。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('发送全局记忆', style: TextStyle(fontSize: 13)),
            value: _globalMemoryEnabled,
            onChanged: (value) => setState(() => _globalMemoryEnabled = value),
          ),
          Opacity(
            // 契约 §7.15：关闭时下方条目置灰 0.45 并禁用。
            opacity: _globalMemoryEnabled ? 1 : 0.45,
            child: Column(
              children: [
                for (final m in _memories.where(
                  (m) => m.scope == AiMemoryScope.global,
                ))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    enabled: _globalMemoryEnabled,
                    title: Text(m.title, style: const TextStyle(fontSize: 13)),
                    subtitle: Text(
                      m.content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: t.colors.hint),
                    ),
                    trailing: Switch(
                      value: m.enabled && _globalMemoryEnabled,
                      onChanged: _globalMemoryEnabled
                          ? (v) async {
                              await ref.read(aiRepositoryProvider).updateMemory(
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
                              await _load();
                            }
                          : null,
                    ),
                  ),
                if (_memories
                    .where((m) => m.scope == AiMemoryScope.global)
                    .isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '还没有全局记忆条目',
                      style: TextStyle(fontSize: 11, color: t.colors.hint),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _globalMemoryEnabled ? _addMemory : null,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('新增记忆', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '全局记忆与单会话记忆是两套独立设置，发送时都带上，全局在前。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
          const Divider(height: 24),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.delete_sweep_outlined,
              size: 20,
              color: t.colors.danger,
            ),
            title: Text(
              '清空所有 AI 会话',
              style: TextStyle(fontSize: 13, color: t.colors.danger),
            ),
            onTap: _clearAllSessions,
          ),
          // v3.0 契约 §2.4：软删是「本地永不动数据」的体现，
          // 但用户有权要求真删。两者并存，让用户自己选。
          Divider(height: 1, color: t.colors.border),
          Text(
            '删除的会话与消息将被物理移除，不可恢复。记忆与卡片不受影响。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.delete_forever_outlined,
              size: 20,
              color: t.colors.danger,
            ),
            title: Text(
              '彻底清除 AI 对话',
              style: TextStyle(fontSize: 13, color: t.colors.danger),
            ),
            onTap: _purgeAll,
          ),
        ],
      ),
    );
  }

  /// 彻底清除：物理删除会话 + 消息 + 挂在会话上的记忆。
  ///
  /// 二次确认要求用户手输「删除」或 delete —— 这是不可恢复操作，滑一下就删掉的设计不合适。
  /// 只认中文会让非中文输入法用户（以及 adb input text）永远解锁不了，故两者都接受。
  Future<void> _purgeAll() async {
    final repo = ref.read(aiRepositoryProvider);
    final sessions = await repo.listSessions(limit: 1000);
    var messageCount = 0;
    for (final s in sessions) {
      messageCount += (await repo.listMessages(s.id)).length;
    }
    if (!mounted) return;
    if (sessions.isEmpty && messageCount == 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('没有可清除的对话')));
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _PurgeDialog(
        sessionCount: sessions.length,
        messageCount: messageCount,
      ),
    );
    if (ok != true || !mounted) return;
    await repo.purgeAllSessions();
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已彻底清除')));
  }

  Future<void> _addMemory() async {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('新增全局记忆'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NativeTextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: '标题', isDense: true),
            ),
            const SizedBox(height: 10),
            NativeTextField(
              controller: contentController,
              minLines: 2,
              maxLines: 4,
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
      await ref.read(aiRepositoryProvider).addMemory(
            scope: AiMemoryScope.global,
            title: titleController.text.trim().isEmpty
                ? '记忆'
                : titleController.text.trim(),
            content: contentController.text.trim(),
          );
      await _load();
    }
    titleController.dispose();
    contentController.dispose();
  }

  Future<void> _clearAllSessions() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空所有 AI 会话？'),
        content: const Text('会话会被移出列表；笔记与卡片不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final repo = ref.read(aiRepositoryProvider);
    final sessions = await repo.listSessions(limit: 1000);
    for (final s in sessions) {
      await repo.deleteSession(s.id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已清空会话')));
  }
}

/// 彻底清除的二次确认框。
///
/// 自己持有 TextEditingController 并在 dispose 里释放：之前由页面持有，
/// showDialog 一返回就 dispose，而对话框的关闭动画还在重建 TextField，
/// 于是抛 "A TextEditingController was used after being disposed"
/// （widget 测试连报 3 次）。
///
/// 解锁词接受「删除」或 delete（不分大小写）。只认中文会让非中文输入法
/// 用户永远点不到删除按钮——那是可访问性缺陷，不是防误触。
class _PurgeDialog extends StatefulWidget {
  const _PurgeDialog({required this.sessionCount, required this.messageCount});

  final int sessionCount;
  final int messageCount;

  @override
  State<_PurgeDialog> createState() => _PurgeDialogState();
}

class _PurgeDialogState extends State<_PurgeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _unlocked {
    final typed = _controller.text.trim().toLowerCase();
    return typed == '删除' || typed == 'delete';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('彻底清除 AI 对话？'),
      // 可滚的 Column：小屏 / 大字体会把固定高度的 Column 顶到溢出
      // （widget 测试里报过「overflowed by 99637 pixels」）。
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '这会真的删掉 ${widget.sessionCount} 个会话、'
              '${widget.messageCount} 条消息，无法恢复。记忆（全局）与草稿保留。',
              style: const TextStyle(fontSize: 13, height: 1.6),
            ),
            const SizedBox(height: 12),
            NativeTextField(
              controller: _controller,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: '输入「删除」或 delete 以确认',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _unlocked ? () => Navigator.pop(context, true) : null,
          child: const Text('删除'),
        ),
      ],
    );
  }
}
