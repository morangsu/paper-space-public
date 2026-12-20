import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_version.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../error/diagnostics.dart';
import 'sync_medium.dart';
import 'sync_models.dart';
import 'sync_passphrase.dart';
import 'sync_provider.dart';
import 'sync_service.dart';
import 'sync_settings.dart';
import 'webdav_sync_provider.dart';
import 'package:paper_space/core/widgets/native_text_field.dart';

/// /sync：三种介质的双向同步（附录 I / J）。
///
/// 介质：同步文件（SAF，Android 上最稳）、同步文件夹（应用专属目录，可复制路径给桌面客户端）、
/// WebDAV（坚果云/Nextcloud）。加密与合并与介质无关，介质只负责读写一段文本。
class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  final _passphrase = TextEditingController();
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _githubRepo = TextEditingController();
  final _githubBranch = TextEditingController();
  final _githubDir = TextEditingController();
  final _githubToken = TextEditingController();
  final _giteeRepo = TextEditingController();
  final _giteeBranch = TextEditingController();
  final _giteeDir = TextEditingController();
  final _giteeToken = TextEditingController();

  SyncSettings? _settings;
  SyncProvider? _provider;
  String? _folderPath;
  SyncPullResult? _pullResult;
  SyncPushResult? _pushResult;
  bool _busy = false;
  bool _obscurePassphrase = true;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _passphrase.dispose();
    _url.dispose();
    _user.dispose();
    _password.dispose();
    _githubRepo.dispose();
    _githubBranch.dispose();
    _githubDir.dispose();
    _githubToken.dispose();
    _giteeRepo.dispose();
    _giteeBranch.dispose();
    _giteeDir.dispose();
    _giteeToken.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(syncSettingsRepositoryProvider);
    await repo.ensureDeviceId();
    final settings = await repo.load();
    final provider = await providerFor(settings);
    final folder = settings.medium == mediumFolder
        ? (await syncFolderDirectory()).path
        : null;
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _provider = provider;
      _folderPath = folder;
      if (_url.text.isEmpty) _url.text = settings.webdavUrl;
      if (_user.text.isEmpty) _user.text = settings.webdavUser;
      if (_password.text.isEmpty) _password.text = settings.webdavPassword;
      if (_githubRepo.text.isEmpty) _githubRepo.text = settings.githubRepo;
      if (_githubBranch.text.isEmpty) _githubBranch.text = settings.githubBranch;
      if (_githubDir.text.isEmpty) _githubDir.text = settings.githubDirectory;
      if (_githubToken.text.isEmpty) _githubToken.text = settings.githubToken;
      if (_giteeRepo.text.isEmpty) _giteeRepo.text = settings.giteeRepo;
      if (_giteeBranch.text.isEmpty) _giteeBranch.text = settings.giteeBranch;
      if (_giteeDir.text.isEmpty) _giteeDir.text = settings.giteeDirectory;
      if (_giteeToken.text.isEmpty) _giteeToken.text = settings.giteeToken;
    });
  }

  bool get _passphraseOk => _passphrase.text.trim().length >= 6;

  void _generatePassphrase() {
    final generated = generateSyncPassphrase();
    setState(() {
      _passphrase.text = generated;
      _obscurePassphrase = false;
    });
    _toast('已生成 128 位随机口令；请复制到另一台设备并妥善保存');
  }

  Future<void> _copyPassphrase() async {
    final value = _passphrase.text.trim();
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    _toast('口令已复制');
  }

  Future<void> _editDeviceName() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _DeviceNameDialog(
        initial: _settings?.deviceName ?? '',
      ),
    );
    if (name == null || !mounted) return;
    await ref.read(syncSettingsRepositoryProvider).saveDeviceName(name);
    await _load();
    if (!mounted) return;
    _toast('设备名已保存，下次同步生效');
  }

  Future<void> _setMedium(String medium) async {
    await ref.read(syncSettingsRepositoryProvider).saveMedium(medium);
    await _load();
    if (!mounted) return;
    setState(() {
      _pullResult = null;
      _pushResult = null;
    });
  }

  Future<void> _setScope(String scope) async {
    await ref.read(syncSettingsRepositoryProvider).saveScope(scope);
    await _load();
    if (!mounted) return;
    setState(() {
      _pullResult = null;
      _pushResult = null;
    });
  }

  Future<void> _setIncremental(bool enabled) async {
    await ref.read(syncSettingsRepositoryProvider).saveIncremental(enabled);
    await _load();
  }

  Future<void> _setAutoSync(bool enabled) async {
    final repo = ref.read(syncSettingsRepositoryProvider);
    if (!enabled) {
      await repo.saveAutoSync(false);
      // 关闭自动同步后口令也不再留在安全存储里。
      await repo.clearStoredPassphrase();
      await _load();
      if (!mounted) return;
      _toast('已关闭启动自动同步，已存的口令也已清除');
      return;
    }
    if ((_settings?.medium ?? mediumSaf) == mediumSaf) {
      _toast('「同步文件」每次都要手选文件，不能自动同步；请先换介质');
      return;
    }
    if (!_passphraseOk) {
      _toast('开启自动同步需要先在口令框填入至少 6 位口令（会存入系统安全存储）');
      return;
    }
    await repo.saveAutoSync(true, passphrase: _passphrase.text);
    await _load();
    if (!mounted) return;
    _toast('已开启：启动后会先合并对端，再保存本机一次');
  }

  Future<void> _rotatePassphrase() async {
    final current = _passphrase.text.trim();
    if (current.length < 6) {
      _toast('请先在口令框填入当前口令（至少 6 位）');
      return;
    }
    final next = await showDialog<String>(
      context: context,
      builder: (context) => _RotatePassphraseDialog(oldPassphrase: current),
    );
    if (next == null || !mounted) return;
    final provider = _provider;
    if (provider == null) return;
    setState(() => _busy = true);
    try {
      final result = await ref.read(syncServiceProvider).rotatePassphrase(
            oldPassphrase: current,
            newPassphrase: next,
            provider: provider,
          );
      _passphrase.text = next;
      if (!mounted) return;
      setState(() {
        _pushResult = result;
        _pullResult = null;
        _obscurePassphrase = false;
      });
      await _load();
      _toast('口令已轮换并用新口令重写了本机包；其他设备需输入新口令后重新合并');
    } catch (error) {
      diagnostics.record(error, source: 'sync');
      _toast(describeSyncError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveWebDav() async {
    final url = _url.text.trim();
    final urlError = webDavUrlValidationError(url);
    if (urlError != null) {
      _toast(urlError);
      return;
    }
    if (_user.text.trim().isEmpty || _password.text.isEmpty) {
      _toast('账号与应用密码都要填');
      return;
    }
    await ref
        .read(syncSettingsRepositoryProvider)
        .saveWebDav(url: url, user: _user.text, password: _password.text);
    await _load();
    _toast('已保存到本机（密码存安全存储，不上传）');
  }

  Future<void> _clearWebDav() async {
    await ref.read(syncSettingsRepositoryProvider).clearWebDav();
    _url.clear();
    _user.clear();
    _password.clear();
    await _load();
    _toast('已清除 WebDAV 配置');
  }

  Future<void> _saveHost({required bool github}) async {
    final repo = (github ? _githubRepo : _giteeRepo).text.trim();
    final branch = (github ? _githubBranch : _giteeBranch).text.trim();
    final directory = (github ? _githubDir : _giteeDir).text.trim();
    final token = (github ? _githubToken : _giteeToken).text.trim();
    final label = github ? 'GitHub' : 'Gitee';
    if (!repo.contains('/') || repo.startsWith('/') || repo.endsWith('/')) {
      _toast('仓库要写成 owner/repo');
      return;
    }
    if (branch.isEmpty) {
      _toast('分支不能为空');
      return;
    }
    if (token.isEmpty) {
      _toast('Token 不能为空');
      return;
    }
    final repoStore = ref.read(syncSettingsRepositoryProvider);
    if (github) {
      await repoStore.saveGithub(repo: repo, branch: branch, directory: directory, token: token);
    } else {
      await repoStore.saveGitee(repo: repo, branch: branch, directory: directory, token: token);
    }
    await _load();
    _toast('已保存 $label 配置（Token 存安全存储，不上传）');
  }

  Future<void> _clearHost({required bool github}) async {
    final repoStore = ref.read(syncSettingsRepositoryProvider);
    if (github) {
      await repoStore.clearGithub();
      _githubRepo.clear();
      _githubToken.clear();
    } else {
      await repoStore.clearGitee();
      _giteeRepo.clear();
      _giteeToken.clear();
    }
    await _load();
    _toast('已清除 ${github ? 'GitHub' : 'Gitee'} 配置');
  }

  Future<void> _testConnection() async {
    final provider = _provider;
    if (provider == null) return;
    setState(() => _busy = true);
    try {
      final ok = await provider.isReady();
      _toast(
        ok
            ? (provider.id == 'github' || provider.id == 'gitee'
                ? '连得上，仓库与 Token 可用'
                : '连得上，目录可读写')
            : '连不上：检查地址、账号与应用密码/Token',
      );
    } catch (error) {
      diagnostics.record(error, source: 'sync');
      _toast(describeSyncError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyFolderPath() async {
    final path = _folderPath;
    if (path == null) return;
    await Clipboard.setData(ClipboardData(text: path));
    _toast('路径已复制');
  }

  Future<void> _pull() async {
    final provider = _provider;
    if (provider == null) return;
    if (!_passphraseOk) {
      _toast('同步口令至少 6 位');
      return;
    }
    setState(() {
      _busy = true;
      _pullResult = null;
    });
    try {
      final result = await ref
          .read(syncServiceProvider)
          .pullNow(passphrase: _passphrase.text, provider: provider);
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
    final provider = _provider;
    if (provider == null) return;
    if (!_passphraseOk) {
      _toast('同步口令至少 6 位');
      return;
    }
    setState(() {
      _busy = true;
      _pushResult = null;
    });
    try {
      final result = await ref
          .read(syncServiceProvider)
          .pushNow(passphrase: _passphrase.text, provider: provider);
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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final settings = _settings;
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
                  child: ContentWidth(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      children: [
                        _statusCard(t, settings),
                        const SizedBox(height: 16),
                        _compatCard(t),
                        const SizedBox(height: 16),
                        _mediumCard(t, settings),
                        const SizedBox(height: 16),
                        _scopeCard(t, settings),
                        const SizedBox(height: 16),
                        _passphraseCard(t),
                        const SizedBox(height: 16),
                        _optionsCard(t, settings),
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusCard(PaperTheme t, SyncSettings? settings) {
    final last = settings?.lastSyncAt;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync_outlined, size: 20, color: t.colors.accentStrong),
              const SizedBox(width: 8),
              const Text(
                '同步状态',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  settings == null ? '读取中…' : '本机：${settings.deviceName}',
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: t.colors.hint),
                ),
              ),
              if (settings != null)
                IconButton(
                  tooltip: '修改设备名',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: _busy ? null : _editDeviceName,
                  icon: Icon(Icons.edit_outlined, size: 16, color: t.colors.hint),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _line(
            t,
            '上次同步',
            last == null ? '还没有同步过' : formatStamp(last.toLocal()),
          ),
          _line(t, '上次对端', settings?.lastPeerName ?? '—'),
          _line(t, '介质', _provider?.label ?? '—'),
        ],
      ),
    );
  }

  Widget _mediumCard(PaperTheme t, SyncSettings? settings) {
    final medium = settings?.medium ?? mediumSaf;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '同步介质',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          // 不用 SegmentedButton：字号放大到 1.3 倍时三段文字会换行并溢出（真机巡检抓到的）。
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in const [
                (
                  value: mediumSaf,
                  label: '同步文件',
                  icon: Icons.description_outlined,
                ),
                (
                  value: mediumFolder,
                  label: '文件夹',
                  icon: Icons.folder_outlined,
                ),
                (
                  value: mediumWebDav,
                  label: 'WebDAV',
                  icon: Icons.cloud_outlined,
                ),
                (
                  value: mediumGithub,
                  label: 'GitHub',
                  icon: Icons.code_outlined,
                ),
                (
                  value: mediumGitee,
                  label: 'Gitee',
                  icon: Icons.code_outlined,
                ),
              ])
                ChoiceChip(
                  avatar: Icon(option.icon, size: 16),
                  label: Text(option.label),
                  selected: medium == option.value,
                  onSelected: _busy ? null : (_) => _setMedium(option.value),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (medium == mediumSaf)
            Text(
              '每次同步各选一次文件：先合并对端，再另存本机。Android 分区存储下这是不需要额外权限的路径。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
          if (medium == mediumFolder) ...[
            Text(
              '自动读写应用专属目录里的同步包，不用每次选文件；桌面同步客户端或 adb 可以拿到这个目录。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
            const SizedBox(height: 8),
            _line(t, '目录', _folderPath ?? '准备中…'),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _copyFolderPath,
              icon: const Icon(Icons.copy_all_outlined, size: 16),
              label: const Text('复制路径'),
            ),
          ],
          if (medium == mediumWebDav) ...[
            Text(
              '填 WebDAV 地址（坚果云填 https://dav.jianguoyun.com/dav/），只支持 HTTPS；'
              '账号与应用密码只存本机（密码存系统安全存储），不上传、不写日志。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
            const SizedBox(height: 10),
            NativeTextField(
              key: const ValueKey('sync-webdav-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                hintText: 'https://dav.example.com/dav/',
              ),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              key: const ValueKey('sync-webdav-user'),
              controller: _user,
              decoration: const InputDecoration(hintText: '账号（邮箱）'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              key: const ValueKey('sync-webdav-password'),
              controller: _password,
              native: false,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                hintText: '应用密码',
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _saveWebDav,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('保存配置'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _testConnection,
                  icon: const Icon(Icons.wifi_tethering, size: 18),
                  label: const Text('测试连接'),
                ),
                if (settings?.hasWebDav ?? false)
                  TextButton(
                    onPressed: _busy ? null : _clearWebDav,
                    child: const Text('清除'),
                  ),
              ],
            ),
            if (settings?.hasWebDav ?? false) ...[
              const SizedBox(height: 6),
              Text(
                '当前已配置：${settings!.webdavUser} @ ${settings.webdavUrl}（密码 ${settings.maskedWebDavPassword}）',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: t.colors.hint,
                ),
              ),
            ],
          ],
          if (medium == mediumGithub) ...[
            Text(
              'GitHub 私有仓库同步，只支持「仅复习进度」范围（请先把上面范围切到仅复习进度）。请先建一个私有仓库，并填细粒度 Token（对该仓库有 Contents 读写权限）；仓库历史会累积每次同步加密包。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
            const SizedBox(height: 10),
            NativeTextField(
              controller: _githubRepo,
              decoration: const InputDecoration(hintText: '仓库 owner/repo'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _githubBranch,
              decoration: const InputDecoration(hintText: '分支（默认 main）'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _githubDir,
              decoration: const InputDecoration(hintText: '目录（可空=仓库根）'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _githubToken,
              native: false,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                hintText: 'Fine-grained Token（Contents 读写）',
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? '显示 Token' : '隐藏 Token',
                  icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _saveHost(github: true),
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('保存配置'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _testConnection,
                  icon: const Icon(Icons.wifi_tethering, size: 18),
                  label: const Text('测试连接'),
                ),
                if (settings?.hasGithub ?? false)
                  TextButton(
                    onPressed: _busy ? null : () => _clearHost(github: true),
                    child: const Text('清除'),
                  ),
              ],
            ),
            if (settings?.hasGithub ?? false) ...[
              const SizedBox(height: 6),
              Text(
                '当前已配置：${settings!.githubRepo} @ ${settings.githubBranch}（Token ${settings.githubToken.isEmpty ? '未存' : '已存安全存储'}）',
                style: TextStyle(fontSize: 11, height: 1.5, color: t.colors.hint),
              ),
            ],
          ],
          if (medium == mediumGitee) ...[
            Text(
              'Gitee 私有仓库同步，只支持「仅复习进度」范围（请先把上面范围切到仅复习进度）。请先建一个私有仓库，并填私人令牌（projects 权限）；仓库历史会累积每次同步加密包。',
              style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
            ),
            const SizedBox(height: 10),
            NativeTextField(
              controller: _giteeRepo,
              decoration: const InputDecoration(hintText: '仓库 owner/repo'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _giteeBranch,
              decoration: const InputDecoration(hintText: '分支（默认 master）'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _giteeDir,
              decoration: const InputDecoration(hintText: '目录（可空=仓库根）'),
            ),
            const SizedBox(height: 8),
            NativeTextField(
              controller: _giteeToken,
              native: false,
              obscureText: _obscurePassword,
              decoration: const InputDecoration(hintText: '私人令牌（projects 权限）'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _saveHost(github: false),
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('保存配置'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _testConnection,
                  icon: const Icon(Icons.wifi_tethering, size: 18),
                  label: const Text('测试连接'),
                ),
                if (settings?.hasGitee ?? false)
                  TextButton(
                    onPressed: _busy ? null : () => _clearHost(github: false),
                    child: const Text('清除'),
                  ),
              ],
            ),
            if (settings?.hasGitee ?? false) ...[
              const SizedBox(height: 6),
              Text(
                '当前已配置：${settings!.giteeRepo} @ ${settings.giteeBranch}（Token ${settings.giteeToken.isEmpty ? '未存' : '已存安全存储'}）',
                style: TextStyle(fontSize: 11, height: 1.5, color: t.colors.hint),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _passphraseCard(PaperTheme t) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '同步口令',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            '多台设备用同一个口令。建议点「生成随机口令」（128 位随机，抗离线暴力破解）；'
            '默认只在内存里，不保存、不上传、不写日志；只有打开「启动后自动同步」时才会把口令存进系统安全存储。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          const SizedBox(height: 12),
          NativeTextField(
            key: const ValueKey('sync-passphrase'),
            controller: _passphrase,
            native: false,
            obscureText: _obscurePassphrase,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '至少 6 位',
              suffixIcon: IconButton(
                tooltip: _obscurePassphrase ? '显示口令' : '隐藏口令',
                icon: Icon(
                  _obscurePassphrase
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () =>
                    setState(() => _obscurePassphrase = !_obscurePassphrase),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('sync-generate-passphrase'),
                onPressed: _busy ? null : _generatePassphrase,
                icon: const Icon(Icons.shuffle_rounded, size: 18),
                label: const Text('生成随机口令'),
              ),
              TextButton.icon(
                key: const ValueKey('sync-copy-passphrase'),
                onPressed: _busy || !_passphraseOk ? null : _copyPassphrase,
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('复制口令'),
              ),
            ],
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
          const Text(
            '同步动作',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            (_settings?.scope ?? syncScopeFull) == syncScopeProgress
                ? '建议顺序：先合并对端，再保存本机。仅进度包不含笔记正文和向量，两台设备需要已有相同卡库；本机找不到的卡片会跳过。'
                : '建议顺序：先合并对端，再保存本机——这样推出去的包里已经包含刚合并的内容。',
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
                label: const Text('合并对端'),
              ),
              OutlinedButton.icon(
                onPressed: _busy || !_passphraseOk ? null : _push,
                icon: const Icon(Icons.upload_outlined, size: 18),
                label: const Text('保存本机'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _optionsCard(PaperTheme t, SyncSettings? settings) {
    final auto = settings?.autoSync ?? false;
    final incremental = settings?.incremental ?? false;
    final medium = settings?.medium ?? mediumSaf;
    final stored = settings?.hasStoredPassphrase ?? false;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '同步选项',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启动后自动同步一次', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              auto
                  ? '已开启。口令存系统安全存储；启动后先合并所有对端，再保存本机。'
                  : (medium == mediumSaf
                      ? '「同步文件」每次要手选文件，无法自动同步。'
                      : '默认关闭。开启会把口令存入系统安全存储，供启动时使用。'),
              style: TextStyle(fontSize: 11, height: 1.5, color: t.colors.hint),
            ),
            value: auto,
            onChanged: _busy ? null : _setAutoSync,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('增量同步（仅进度包）', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              incremental
                  ? '只发相对「所有对端都已确认的基线」的变化；对端未确认前自动回退全量。'
                  : '默认关闭，每次发完整进度包。开启后只发变化，多端都确认后基线前移。',
              style: TextStyle(fontSize: 11, height: 1.5, color: t.colors.hint),
            ),
            value: incremental,
            onChanged: _busy ? null : _setIncremental,
          ),
          const SizedBox(height: 8),
          Text(
            stored
                ? '同步口令当前已存系统安全存储（仅开启自动同步时保存）。'
                : '同步口令当前只在内存里，不保存、不上传、不写日志。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy || !_passphraseOk ? null : _rotatePassphrase,
            icon: const Icon(Icons.key_outlined, size: 18),
            label: const Text('轮换口令'),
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
              Icon(
                Icons.check_circle_outline,
                size: 20,
                color: t.colors.success,
              ),
              const SizedBox(width: 8),
              const Text(
                '合并完成',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                formatStamp(result.at.toLocal()),
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _line(t, '对端', '${result.peer.deviceName}（${result.peer.summary}）'),
          if (result.mergedPeers.length > 1)
            _line(t, '已合并', '${result.mergedPeers.length} 份对端包'),
          if (result.skippedPeers > 0)
            _line(t, '已跳过', '${result.skippedPeers} 份（见下方提示）'),
          _line(t, '结果', report.summary),
          for (final warning in result.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '· $warning',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: t.colors.hint,
                ),
              ),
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
              Icon(
                Icons.check_circle_outline,
                size: 20,
                color: t.colors.success,
              ),
              const SizedBox(width: 8),
              const Text(
                '已保存本机包',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '${(result.bytes / 1024).toStringAsFixed(1)} KB',
                style: TextStyle(fontSize: 11, color: t.colors.hint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _line(
            t,
            '内容',
            result.incremental
                ? '增量 ${result.totalRows} 行数据（较全量少 ${result.omittedRows} 行），已用口令加密'
                : '${result.totalRows} 行数据，已用口令加密',
          ),
          _line(t, '时间', formatStamp(result.at.toLocal())),
        ],
      ),
    );
  }

  Widget _compatCard(PaperTheme t) {
    return PaperCard(
      key: const ValueKey('sync-compat-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: t.colors.warning),
              const SizedBox(width: 6),
              const Text(
                '版本兼容提醒',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '当前 App $appVersionString · 同步信封 v$argon2EnvelopeVersion（Argon2id）。',
            style: TextStyle(fontSize: 11, color: t.colors.text2),
          ),
          const SizedBox(height: 4),
          Text(
            '升级后请把所有参与同步的设备都更新到同版本再推送/合并：旧版 App 无法解开 Argon2id 新包；旧 PBKDF2 包仍可读取。'
            'FSRS 自定义权重使用 schema 3，旧版读取会回退默认权重。同步不会自动探测对端 App 版本；遇到「版本高于本机支持」时请先升级对端或本机。',
            style: TextStyle(
              fontSize: 11,
              height: 1.6,
              color: t.colors.hint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rulesCard(PaperTheme t) {
    const rules = <String>[
      '加密：AES-256-GCM，新包密钥由口令经 Argon2id（64 MiB、3 次、4 并行）派生，旧 PBKDF2 包仍可兼容解封；文件里没有明文卡片。',
      '新包需要两台设备都升级 App；旧版 App 会提示不支持新包。',
      '冲突：同一篇笔记按 updated_at，新的一侧胜；卡片 FSRS 状态取复习次数多、上次复习更晚的一侧。',
      '删除会随 updated_at 传播；从没见过的笔记不会被「补偿删除」。',
      '同名科目合并，保留本机学习参数；界面偏好与引导标记不同步。',
      '同一个口令两边都要有；换了口令，旧包解不开就跳过，等对端用新口令再出一份。',
    ];
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '同步规则',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          for (final rule in rules)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '· $rule',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _scopeCard(PaperTheme t, SyncSettings? settings) {
    final scope = settings?.scope ?? syncScopeFull;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '同步范围',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('完整备份'),
                selected: scope == syncScopeFull,
                onSelected: _busy ? null : (_) => _setScope(syncScopeFull),
              ),
              ChoiceChip(
                label: const Text('仅复习进度'),
                selected: scope == syncScopeProgress,
                onSelected: _busy ? null : (_) => _setScope(syncScopeProgress),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            scope == syncScopeProgress
                ? '只传卡片 FSRS 进度、复习日志和每日计数，不含笔记正文、图片和向量；不能用来同步新卡库，两台设备需要已有相同卡片。'
                : '完整备份包：包含科目、笔记正文、卡片进度、复习日志、每日计数和 AI 数据，不含图片与向量。',
            style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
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
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: t.colors.hint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                height: 1.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 修改设备名：同步包里会带上这个名字，对端「合并对端」时就能分清是哪台设备。
/// controller 由对话框自己持有，避免退场动画期间触发 TextField 的断言。
class _DeviceNameDialog extends StatefulWidget {
  const _DeviceNameDialog({required this.initial});

  final String initial;

  @override
  State<_DeviceNameDialog> createState() => _DeviceNameDialogState();
}

class _DeviceNameDialogState extends State<_DeviceNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _controller.text.trim();
    Navigator.pop(context, v.isEmpty ? null : v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('设备名'),
      content: NativeTextField(
        controller: _controller,
        autofocus: true,
        maxLength: 24,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(hintText: '给这台设备起个名字（如：平板 / 手机）'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(onPressed: _submit, child: const Text(AppStrings.confirm)),
      ],
    );
  }
}

/// 口令轮换：输入当前口令确认后，再输两遍新口令。
class _RotatePassphraseDialog extends StatefulWidget {
  const _RotatePassphraseDialog({required this.oldPassphrase});

  final String oldPassphrase;

  @override
  State<_RotatePassphraseDialog> createState() => _RotatePassphraseDialogState();
}

class _RotatePassphraseDialogState extends State<_RotatePassphraseDialog> {
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    final a = _next.text.trim();
    final b = _confirm.text.trim();
    if (a.length < 6) {
      setState(() => _error = '新口令至少 6 位');
      return;
    }
    if (a == widget.oldPassphrase.trim()) {
      setState(() => _error = '新口令不能和当前口令一样');
      return;
    }
    if (a != b) {
      setState(() => _error = '两次输入的新口令不一致');
      return;
    }
    Navigator.pop(context, a);
  }

  void _generate() {
    final generated = generateSyncPassphrase();
    setState(() {
      _next.text = generated;
      _confirm.text = generated;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('轮换口令'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '会先用当前口令验证现有包，再用新口令重写本机包。其他设备需输入新口令才能解开；旧包在它们那里仍可用旧口令合并，本机会跳过解不开的包。',
            style: TextStyle(fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 12),
          NativeTextField(
            controller: _next,
            native: false,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(hintText: '新口令（至少 6 位）'),
          ),
          const SizedBox(height: 8),
          NativeTextField(
            controller: _confirm,
            native: false,
            obscureText: true,
            decoration: const InputDecoration(hintText: '再输一遍新口令'),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('sync-rotate-generate-passphrase'),
              onPressed: _generate,
              icon: const Icon(Icons.shuffle_rounded, size: 18),
              label: const Text('生成随机口令并填入'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(onPressed: _submit, child: const Text(AppStrings.confirm)),
      ],
    );
  }
}
