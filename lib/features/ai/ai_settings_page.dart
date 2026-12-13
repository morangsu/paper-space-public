import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'ai_repository.dart';

/// /settings/ai —— 设置 · AI（契约 §3.8）。
///
/// 四块：本地模型 → 云端 AI → 会话列表 → 默认设置（全局记忆 + 清空会话）。
class AiSettingsPage extends ConsumerStatefulWidget {
  const AiSettingsPage({super.key});

  @override
  ConsumerState<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends ConsumerState<AiSettingsPage> {
  final _provider = TextEditingController();
  final _model = TextEditingController();
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();

  bool _hasKey = false;
  bool _enabled = false;
  bool _wideSessionList = true;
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
    _provider.dispose();
    _model.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final hasKey = await ref.read(aiSecretStoreProvider).hasApiKey();
    final memories = await ref.read(aiRepositoryProvider).listMemories();
    if (!mounted) return;
    setState(() {
      _hasKey = hasKey;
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
                child: Text('bge-small-zh-v1.5', style: TextStyle(fontSize: 13)),
              ),
              Text(
                '已就绪',
                style: TextStyle(fontSize: 11, color: t.colors.success),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '向量检索在 v2.1 启用；本阶段先用关键词 + 标签召回。',
            style: TextStyle(fontSize: 11, color: t.colors.hint),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.block, size: 16, color: t.colors.text3),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('PP-OCRv6_small', style: TextStyle(fontSize: 13)),
              ),
              Text(
                'v3 开放',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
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
            },
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _provider,
            decoration: const InputDecoration(
              labelText: '服务商',
              hintText: 'openai / deepseek / custom',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          // 契约 §7.16：必须有独立的「模型名」输入框。
          TextField(
            controller: _model,
            decoration: const InputDecoration(
              labelText: '模型名',
              hintText: '例如 gpt-4o-mini / deepseek-chat',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _baseUrl,
            decoration: const InputDecoration(
              labelText: 'Base URL',
              hintText: 'https://api.example.com/v1',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _apiKey,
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
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _hasKey ? _clearKey : null,
                  child: const Text('清除密钥'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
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
    final key = _apiKey.text.trim();
    if (key.isNotEmpty) {
      await ref.read(aiSecretStoreProvider).saveApiKey(key);
    }
    _apiKey.clear();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存（密钥已加密）')),
    );
  }

  Future<void> _clearKey() async {
    await ref.read(aiSecretStoreProvider).clearApiKey();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('密钥已清除')),
    );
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
            onChanged: (value) => setState(() => _wideSessionList = value),
          ),
        ],
      ),
    );
  }

  /// ④ 默认设置：全局记忆（总开关在条目**之前**，契约 §7.15）+ 清空会话。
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
                for (final m in _memories.where((m) => m.scope == AiMemoryScope.global))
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
                if (_memories.where((m) => m.scope == AiMemoryScope.global).isEmpty)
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
            leading: Icon(Icons.delete_sweep_outlined, size: 20, color: t.colors.danger),
            title: Text(
              '清空所有 AI 会话',
              style: TextStyle(fontSize: 13, color: t.colors.danger),
            ),
            onTap: _clearAllSessions,
          ),
        ],
      ),
    );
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
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: '标题', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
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
        title: titleController.text.trim().isEmpty ? '记忆' : titleController.text.trim(),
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已清空会话')),
    );
  }
}
