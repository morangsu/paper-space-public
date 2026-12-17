import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../sync/sync_provider.dart';
import 'practice_sync_medium.dart';
import 'practice_sync_service.dart';
import 'practice_sync_settings.dart';

/// 独立刷题同步页：账号/Token、目录、口令全部与 FSRS 同步分开。
class PracticeSyncPage extends ConsumerStatefulWidget {
  const PracticeSyncPage({super.key});

  @override
  ConsumerState<PracticeSyncPage> createState() => _PracticeSyncPageState();
}

class _PracticeSyncPageState extends ConsumerState<PracticeSyncPage> {
  final _passphrase = TextEditingController();
  final _webdavUrl = TextEditingController();
  final _webdavUser = TextEditingController();
  final _webdavPassword = TextEditingController();
  final _webdavDirectory = TextEditingController();
  final _githubRepo = TextEditingController();
  final _githubBranch = TextEditingController();
  final _githubDirectory = TextEditingController();
  final _githubToken = TextEditingController();
  final _giteeRepo = TextEditingController();
  final _giteeBranch = TextEditingController();
  final _giteeDirectory = TextEditingController();
  final _giteeToken = TextEditingController();

  PracticeSyncSettings? _settings;
  PracticeSyncReport? _result;
  String? _error;
  String _medium = practiceMediumWebDav;
  bool _loading = true;
  bool _busy = false;
  bool _obscurePassphrase = true;
  bool _obscureWebdav = true;
  bool _obscureGithub = true;
  bool _obscureGitee = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _passphrase,
      _webdavUrl,
      _webdavUser,
      _webdavPassword,
      _webdavDirectory,
      _githubRepo,
      _githubBranch,
      _githubDirectory,
      _githubToken,
      _giteeRepo,
      _giteeBranch,
      _giteeDirectory,
      _giteeToken,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(practiceSyncSettingsRepositoryProvider);
    try {
      await repo.ensureDeviceId();
      final settings = await repo.load();
      final storedPassphrase = settings.autoSync
          ? await repo.readStoredPassphrase()
          : null;
      if (!mounted) return;
      _applySettings(settings);
      if (_passphrase.text.trim().isEmpty &&
          storedPassphrase != null &&
          storedPassphrase.trim().length >= 6) {
        _passphrase.text = storedPassphrase.trim();
      }
      setState(() {
        _settings = settings;
        _medium = settings.medium;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取刷题同步配置失败：$e';
      });
    }
  }

  void _applySettings(PracticeSyncSettings settings) {
    _webdavUrl.text = settings.webdavUrl;
    _webdavUser.text = settings.webdavUser;
    _webdavPassword.text = settings.webdavPassword;
    _webdavDirectory.text = settings.webdavDirectory;
    _githubRepo.text = settings.githubRepo;
    _githubBranch.text = settings.githubBranch;
    _githubDirectory.text = settings.githubDirectory;
    _githubToken.text = settings.githubToken;
    _giteeRepo.text = settings.giteeRepo;
    _giteeBranch.text = settings.giteeBranch;
    _giteeDirectory.text = settings.giteeDirectory;
    _giteeToken.text = settings.giteeToken;
  }

  Future<void> _setIncremental(bool enabled) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(practiceSyncSettingsRepositoryProvider)
          .saveIncremental(enabled);
      final settings = await ref
          .read(practiceSyncSettingsRepositoryProvider)
          .load();
      if (!mounted) return;
      setState(() => _settings = settings);
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('保存增量同步开关失败：$e')));
    }
  }

  String? _validateMediumFields() {
    switch (_medium) {
      case practiceMediumWebDav:
        if (_webdavUrl.text.trim().isEmpty ||
            _webdavUser.text.trim().isEmpty ||
            _webdavPassword.text.trim().isEmpty) {
          return 'WebDAV 需要填写地址、账号和应用密码';
        }
      case practiceMediumGithub:
        if (!_githubRepo.text.trim().contains('/') ||
            _githubToken.text.trim().isEmpty) {
          return 'GitHub 需要填写 owner/repo 和 Token';
        }
      case practiceMediumGitee:
        if (!_giteeRepo.text.trim().contains('/') ||
            _giteeToken.text.trim().isEmpty) {
          return 'Gitee 需要填写 owner/repo 和私人令牌';
        }
    }
    return null;
  }

  Future<void> _setAutoSync(bool enabled) async {
    if (_busy) return;
    final repo = ref.read(practiceSyncSettingsRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (!enabled) {
        await repo.saveAutoSync(false);
        final settings = await repo.load();
        if (!mounted) return;
        setState(() => _settings = settings);
        messenger.showSnackBar(
          const SnackBar(content: Text('已关闭启动自动同步，已存口令也已清除')),
        );
        return;
      }
      final problem = _validateMediumFields();
      if (problem != null) {
        messenger.showSnackBar(SnackBar(content: Text(problem)));
        return;
      }
      var passphrase = _passphrase.text.trim();
      if (passphrase.length < 6 && (_settings?.hasStoredPassphrase ?? false)) {
        passphrase = (await repo.readStoredPassphrase()) ?? '';
      }
      if (passphrase.length < 6) {
        messenger.showSnackBar(
          const SnackBar(content: Text('开启自动同步需要先填写至少 6 位刷题同步口令')),
        );
        return;
      }
      await _saveConfig();
      await repo.saveAutoSync(true, passphrase: passphrase);
      _passphrase.text = passphrase;
      final settings = await repo.load();
      if (!mounted) return;
      setState(() => _settings = settings);
      messenger.showSnackBar(
        const SnackBar(content: Text('已开启：启动后会先合并对端，再按需写回本机包')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('保存自动同步设置失败：$e')));
    }
  }

  Future<void> _setMedium(String medium) async {
    if (_busy || _medium == medium) return;
    setState(() {
      _medium = medium;
      _result = null;
      _error = null;
    });
    try {
      await ref.read(practiceSyncSettingsRepositoryProvider).saveMedium(medium);
      _settings = await ref.read(practiceSyncSettingsRepositoryProvider).load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '保存同步方式失败：$e');
    }
  }

  Future<void> _saveConfig() async {
    final repo = ref.read(practiceSyncSettingsRepositoryProvider);
    await repo.saveMedium(_medium);
    switch (_medium) {
      case practiceMediumWebDav:
        await repo.saveWebDav(
          url: _webdavUrl.text,
          user: _webdavUser.text,
          password: _webdavPassword.text,
          directory: _webdavDirectory.text,
        );
      case practiceMediumGithub:
        await repo.saveGithub(
          repo: _githubRepo.text,
          branch: _githubBranch.text,
          directory: _githubDirectory.text,
          token: _githubToken.text,
        );
      case practiceMediumGitee:
        await repo.saveGitee(
          repo: _giteeRepo.text,
          branch: _giteeBranch.text,
          directory: _giteeDirectory.text,
          token: _giteeToken.text,
        );
      case practiceMediumFolder:
        // 文件夹介质不需要账号或 Token。
        break;
    }
    final current = await repo.load();
    if (current.autoSync) {
      final passphrase = _passphrase.text.trim();
      if (passphrase.length >= 6) {
        await repo.saveAutoSync(true, passphrase: passphrase);
      } else {
        // 自动同步已开启、但用户把口令清空后保存：关闭自动同步，避免留住旧口令。
        await repo.saveAutoSync(false);
      }
    }
  }

  String? _validateForSync() {
    final problem = _validateMediumFields();
    if (problem != null) return problem;
    if (_passphrase.text.trim().length < 6) {
      return '刷题同步口令至少 6 位';
    }
    return null;
  }

  Future<void> _sync() async {
    if (_busy) return;
    final problem = _validateForSync();
    if (problem != null) {
      setState(() {
        _error = problem;
        _result = null;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      await _saveConfig();
      // 首次升级后可能还没打开过刷题页；先经仓储加载，触发旧 JSON → SQLite 迁移。
      await ref.read(practiceRepositoryProvider).load();
      final report = await ref
          .read(practiceSyncServiceProvider)
          .syncNow(passphrase: _passphrase.text);
      // 同步会直接从 SQLite 合并；让刷题仓储丢掉内存缓存，题库页重新加载。
      ref.invalidate(practiceRepositoryProvider);
      ref.invalidate(practiceDataProvider);
      final settings = await ref
          .read(practiceSyncSettingsRepositoryProvider)
          .load();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _result = report;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = describeSyncError(e);
      });
      messenger.showSnackBar(
        SnackBar(content: Text('刷题同步失败：${describeSyncError(e)}')),
      );
    }
  }

  Future<void> _saveOnly() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _saveConfig();
      final settings = await ref
          .read(practiceSyncSettingsRepositoryProvider)
          .load();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _busy = false;
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('刷题同步配置已保存（凭据只进系统安全存储）')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '保存刷题同步配置失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeader(
                    title: '刷题同步',
                    subtitle: '独立于 FSRS · 独立账号/Token/口令',
                    showBack: true,
                  ),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _buildBody(context, t),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, PaperTheme t) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('本机设备', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                _settings?.deviceName ?? '—',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _settings?.lastSyncAt == null
                    ? '还没有同步过'
                    : '上次同步：${_formatTime(_settings!.lastSyncAt!)}',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '云端账号 / Token',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '这里的账号、Token 和目录只用于刷题同步，不与 FSRS 同步共用；'
                'WebDAV 密码 / GitHub Token / Gitee Token 只存系统安全存储。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _mediumChip('WebDAV', practiceMediumWebDav),
                  _mediumChip('GitHub', practiceMediumGithub),
                  _mediumChip('Gitee', practiceMediumGitee),
                  _mediumChip('文件夹', practiceMediumFolder),
                ],
              ),
              const SizedBox(height: 12),
              ..._mediumFields(context),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  key: const ValueKey('practice-sync-save-config'),
                  onPressed: _busy ? null : _saveOnly,
                  child: const Text('保存配置'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('同步策略', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              SwitchListTile(
                key: const ValueKey('practice-sync-incremental'),
                contentPadding: EdgeInsets.zero,
                title: const Text('增量同步', style: TextStyle(fontSize: 14)),
                subtitle: Text(
                  _settings?.incremental ?? true
                      ? '首次或无可用基线时全量；之后只上传变化的行'
                      : '关闭：每次推送完整包（图片仍拆成资产文件）',
                  style: const TextStyle(fontSize: 12, height: 1.5),
                ),
                value: _settings?.incremental ?? true,
                onChanged: (_busy || _settings == null)
                    ? null
                    : _setIncremental,
              ),
              SwitchListTile(
                key: const ValueKey('practice-sync-auto'),
                contentPadding: EdgeInsets.zero,
                title: const Text('启动后自动同步一次', style: TextStyle(fontSize: 14)),
                subtitle: Text(
                  _autoSubtitle(_settings),
                  style: const TextStyle(fontSize: 12, height: 1.5),
                ),
                value: _settings?.autoSync ?? false,
                onChanged: (_busy || _settings == null) ? null : _setAutoSync,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('同步口令', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                '两台设备要填同一个口令。开启自动同步时口令存系统安全存储（关闭时清除）；'
                '未开启时只在本次同步中使用，不落盘。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('practice-sync-passphrase'),
                controller: _passphrase,
                enabled: !_busy,
                obscureText: _obscurePassphrase,
                decoration: InputDecoration(
                  labelText: '刷题同步口令（至少 6 位）',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassphrase ? '显示口令' : '隐藏口令',
                    onPressed: () => setState(
                      () => _obscurePassphrase = !_obscurePassphrase,
                    ),
                    icon: Icon(
                      _obscurePassphrase
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('practice-sync-now'),
                onPressed: _busy ? null : _sync,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded),
                label: Text(_busy ? '同步中…' : '双向同步'),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          PaperCard(
            color: t.colors.danger.withValues(alpha: 0.06),
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: t.colors.danger,
              ),
            ),
          ),
        ],
        if (_result != null) ...[
          const SizedBox(height: 12),
          _resultCard(context, t, _result!),
        ],
        const SizedBox(height: 16),
        Text(
          '只同步刷题库、题目和每题统计。不同步：未完成练习断点、AI 判分设置、'
          'FSRS 卡库。大图拆成独立加密资产文件，主包只留引用（小图仍内嵌）；'
          '旧版同步页与新版互不兼容，两台设备需一起升级。同步前仍可在刷题页导出备份。',
          style: TextStyle(fontSize: 12, height: 1.75, color: t.colors.hint),
        ),
      ],
    );
  }

  String _autoSubtitle(PracticeSyncSettings? settings) {
    if (settings == null) return '';
    if (settings.autoSync && !settings.hasStoredPassphrase) {
      return '已开启，但安全存储里没有口令；请重新填写口令并保存，或关闭后重开';
    }
    if (settings.autoSync) {
      return '启动后会先合并对端，再按需写回本机包；口令已存系统安全存储';
    }
    return '开启时把口令存系统安全存储，关闭时清除；只对已保存的介质配置生效';
  }

  Widget _mediumChip(String label, String value) => ChoiceChip(
    label: Text(label),
    selected: _medium == value,
    onSelected: _busy ? null : (_) => _setMedium(value),
  );

  List<Widget> _mediumFields(BuildContext context) {
    final t = PaperTheme.of(context);
    switch (_medium) {
      case practiceMediumWebDav:
        return [
          _field(
            key: const ValueKey('practice-sync-webdav-url'),
            controller: _webdavUrl,
            label: 'WebDAV 地址',
            hint: '例如 https://dav.jianguoyun.com/dav/',
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('practice-sync-webdav-user'),
            controller: _webdavUser,
            label: 'WebDAV 账号',
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('practice-sync-webdav-password'),
            controller: _webdavPassword,
            enabled: !_busy,
            obscureText: _obscureWebdav,
            decoration: InputDecoration(
              labelText: '应用密码',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscureWebdav ? '显示密码' : '隐藏密码',
                onPressed: () =>
                    setState(() => _obscureWebdav = !_obscureWebdav),
                icon: Icon(
                  _obscureWebdav
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('practice-sync-webdav-dir'),
            controller: _webdavDirectory,
            label: '同步目录',
            hint: '建议与主同步分开，例如 paper_space_practice',
          ),
        ];
      case practiceMediumGithub:
        return [
          _field(
            key: const ValueKey('practice-sync-github-repo'),
            controller: _githubRepo,
            label: 'GitHub 仓库',
            hint: 'owner/repo（建议为刷题单独建一个私有仓库）',
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('practice-sync-github-branch'),
            controller: _githubBranch,
            label: '分支',
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('practice-sync-github-dir'),
            controller: _githubDirectory,
            label: '目录',
            hint: '例如 practice',
          ),
          const SizedBox(height: 10),
          _secretField(
            key: const ValueKey('practice-sync-github-token'),
            controller: _githubToken,
            label: 'GitHub Token（需该仓库 Contents 读写权限）',
            obscure: _obscureGithub,
            onToggle: () => setState(() => _obscureGithub = !_obscureGithub),
          ),
        ];
      case practiceMediumGitee:
        return [
          _field(
            key: const ValueKey('practice-sync-gitee-repo'),
            controller: _giteeRepo,
            label: 'Gitee 仓库',
            hint: 'owner/repo（建议为刷题单独建一个私有仓库）',
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('practice-sync-gitee-branch'),
            controller: _giteeBranch,
            label: '分支',
          ),
          const SizedBox(height: 10),
          _field(
            key: const ValueKey('practice-sync-gitee-dir'),
            controller: _giteeDirectory,
            label: '目录',
            hint: '例如 practice',
          ),
          const SizedBox(height: 10),
          _secretField(
            key: const ValueKey('practice-sync-gitee-token'),
            controller: _giteeToken,
            label: 'Gitee 私人令牌（projects 权限）',
            obscure: _obscureGitee,
            onToggle: () => setState(() => _obscureGitee = !_obscureGitee),
          ),
        ];
      case practiceMediumFolder:
        return [
          Text(
            '使用应用专属目录下的 practice_sync/。两台设备需共享同一文件夹（例如通过系统文件同步），'
            '不涉及任何账号或 Token。',
            style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.hint),
          ),
        ];
      default:
        return const [];
    }
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
    String? hint,
  }) => TextField(
    key: key,
    controller: controller,
    enabled: !_busy,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
    ),
  );

  Widget _secretField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
  }) => TextField(
    key: key,
    controller: controller,
    enabled: !_busy,
    obscureText: obscure,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        tooltip: obscure ? '显示' : '隐藏',
        onPressed: onToggle,
        icon: Icon(
          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );

  Widget _resultCard(
    BuildContext context,
    PaperTheme t,
    PracticeSyncReport report,
  ) {
    return PaperCard(
      color: t.colors.success.withValues(alpha: 0.07),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            report.pushed ? '刷题同步完成' : '刷题同步检查完成',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            '合并对端 ${report.peersMerged} 台 · 跳过 ${report.peersSkipped} 个包',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '变化：题库 ${report.banksChanged} · 题目 ${report.questionsChanged} · '
            '统计 ${report.statsChanged}',
            style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.text2),
          ),
          const SizedBox(height: 2),
          Text(
            report.pushed
                ? '${report.incremental ? '增量' : '全量'}推送 ${report.rowsSent}/${report.rowsTotal} 行 · '
                      '图片资产 上传 ${report.assetsUploaded} / 下载 ${report.assetsDownloaded} · '
                      '上传 ${_formatBytes(report.bytesUploaded)}'
                : '数据没有变化，未重复写包；图片资产 下载 ${report.assetsDownloaded}',
            style: TextStyle(fontSize: 12, height: 1.6, color: t.colors.text2),
          ),
          for (final warning in report.warnings) ...[
            const SizedBox(height: 4),
            Text(
              warning,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: t.colors.warning,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }

  String _formatTime(DateTime at) {
    String two(int value) => value < 10 ? '0$value' : '$value';
    return '${at.year}-${two(at.month)}-${two(at.day)} '
        '${two(at.hour)}:${two(at.minute)}';
  }
}
