import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../error/diagnostics.dart';
import 'saf_file_sync_provider.dart';
import 'sync_provider.dart';
import 'sync_service.dart';
import 'sync_settings.dart';

/// /sync：文件式双向同步（附录 I）。
///
/// 两步走：先「合并对端」（选对端包 → 解密 → 合并），再「保存本机」（导出 → 加密 → 另存）。
/// 介质用 SAF 选文件：Android 分区存储下这是不需要额外权限就能落到网盘目录的唯一路子。
class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  static const _provider = SafFileSyncProvider();

  final _passphrase = TextEditingController();
  SyncSettings? _settings;
  SyncPullResult? _pullResult;
  SyncPushResult? _pushResult;
  bool _busy = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(syncSettingsRepositoryProvider);
    await repo.ensureDeviceId();
    final settings = await repo.load();
    if (!mounted) return;
    setState(() => _settings = settings);
  }

  bool get _passphraseOk => _passphrase.text.trim().length >= 6;

  Future<void> _pull() async {
    if (!_passphraseOk) {
      _toast('同步口令至少 6 位');
      return;
    }
    setState(() {
      _busy = true;
      _pullResult = null;
    });
    try {
      final result = await ref.read(syncServiceProvider).pullNow(
            passphrase: _passphrase.text,
            provider: _provider,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      setState(() => _pullResult = result);
      await _load();
    } catch (error) {
      diagnostics.record(error, source: 'sync');
      _toast(describeSyncError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _push() async {
    if (!_passphraseOk) {
      _toast('同步口令至少 6 位');
      return;
    }
    setState(() {
      _busy = true;
      _pushResult = null;
    });
    try {
      final result = await ref.read(syncServiceProvider).pushNow(
            passphrase: _passphrase.text,
            provider: _provider,
          );
      if (!mounted) return;
      setState(() => _pushResult = result);
      await _load();
    } catch (error) {
      diagnostics.record(error, source: 'sync');
      _toast(describeSyncError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageHeader(
                  title: AppStrings.syncTitle,
                  subtitle: AppStrings.syncSubtitle,
                  showBack: true,
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    children: [
                      _statusCard(t),
                      const SizedBox(height: 16),
                      _passphraseCard(t),
                      const SizedBox(height: 16),
                      _actionsCard(t),
                      if (_pullResult != null) ...[
                        const SizedBox(height: 16),
                        _pullCard(t, _pullResult!),
                      ],
                      if (_pushResult != null) ...[
                        const SizedBox(height: 16),
                        _pushCard(t, _pushResult!),
                      ],
                      const SizedBox(height: 16),
                      _rulesCard(t),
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

  Widget _statusCard(PaperTheme t) {
    final settings = _settings;
    final last = settings?.lastSyncAt;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync_outlined, size: 20, color: t.colors.accentStrong),
              const SizedBox(width: 8),
              const Text('同步状态', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(
                settings == null ? '读取中…' : '本机：${settings.deviceName}',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _line(t, '上次同步', last == null ? '还没有同步过' : formatStamp(last.toLocal())),
          _line(t, '上次对端', settings?.lastPeerName ?? '—'),
          _line(t, '介质', '${_provider.label}（每次由你选择文件）'),
        ],
      ),
    );
  }

  Widget _passphraseCard(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('同步口令', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            '两台设备用同一个口令。口令只在内存里，不保存、不上传、不写日志。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passphrase,
            obscureText: _obscure,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '至少 6 位',
              suffixIcon: IconButton(
                tooltip: _obscure ? '显示口令' : '隐藏口令',
                icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionsCard(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('同步动作', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            '建议顺序：先合并对端，再保存本机——这样推出去的包里已经包含刚合并的内容。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy || !_passphraseOk ? null : _pull,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_outlined, size: 18),
                label: const Text('合并对端文件'),
              ),
              OutlinedButton.icon(
                onPressed: _busy || !_passphraseOk ? null : _push,
                icon: const Icon(Icons.upload_outlined, size: 18),
                label: const Text('保存本机文件'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pullCard(PaperTheme t, SyncPullResult result) {
    final report = result.report;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_outline, size: 20, color: t.colors.success),
              const SizedBox(width: 8),
              const Text('合并完成', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(formatStamp(result.at.toLocal()), style: TextStyle(fontSize: 11, color: t.colors.hint)),
            ],
          ),
          const SizedBox(height: 10),
          _line(t, '对端', '${result.peer.deviceName}（${result.peer.summary}）'),
          _line(t, '结果', report.summary),
          if (result.otherPeers > 0) _line(t, '其他对端', '还有 ${result.otherPeers} 份未合并'),
          for (final warning in result.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('· $warning', style: TextStyle(fontSize: 11, height: 1.5, color: t.colors.hint)),
            ),
        ],
      ),
    );
  }

  Widget _pushCard(PaperTheme t, SyncPushResult result) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_outline, size: 20, color: t.colors.success),
              const SizedBox(width: 8),
              const Text('已保存本机包', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(
                '${(result.bytes / 1024).toStringAsFixed(1)} KB',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _line(t, '内容', '${result.totalRows} 行数据，已用口令加密'),
          _line(t, '时间', formatStamp(result.at.toLocal())),
        ],
      ),
    );
  }

  Widget _rulesCard(PaperTheme t) {
    const rules = <String>[
      '加密：AES-256-GCM，密钥由口令经 PBKDF2-HMAC-SHA256（21 万次）派生；文件里没有明文卡片。',
      '冲突：同一篇笔记按 updated_at，新的一侧胜；卡片 FSRS 状态取复习次数多、上次复习更晚的一侧。',
      '删除会随 updated_at 传播；从没见过的笔记不会被「补偿删除」。',
      '同名科目合并，保留本机学习参数；界面偏好与引导标记不同步。',
      '同一个口令两边都要有；换了口令，旧包解不开就跳过，等对端用新口令再出一份。',
    ];
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('同步规则', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          for (final rule in rules)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('· $rule', style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint)),
            ),
        ],
      ),
    );
  }

  Widget _line(PaperTheme t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: TextStyle(fontSize: 12, color: t.colors.hint))),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
