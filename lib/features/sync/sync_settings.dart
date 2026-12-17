import 'package:drift/drift.dart' show Variable;
import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';
import 'sync_incremental.dart';
import 'sync_secret_store.dart';
import 'sync_models.dart';

/// 同步相关的本机设置：都存 app_settings 的键值表，不新增 schema。
class SyncSettings {
  const SyncSettings({
    required this.deviceId,
    required this.deviceName,
    this.medium = 'saf',
    this.webdavUrl = '',
    this.webdavUser = '',
    this.webdavPassword = '',
    this.githubRepo = '',
    this.githubBranch = 'main',
    this.githubDirectory = '',
    this.githubToken = '',
    this.giteeRepo = '',
    this.giteeBranch = 'master',
    this.giteeDirectory = '',
    this.giteeToken = '',
    this.scope = syncScopeFull,
    this.autoSync = false,
    this.incremental = false,
    this.hasStoredPassphrase = false,
    this.lastSyncAt,
    this.lastPeerName,
  });

  final String deviceId;
  final String deviceName;

  /// saf / folder / webdav
  final String medium;
  final String webdavUrl;
  final String webdavUser;
  final String webdavPassword;
  final String githubRepo;
  final String githubBranch;
  final String githubDirectory;
  final String githubToken;
  final String giteeRepo;
  final String giteeBranch;
  final String giteeDirectory;
  final String giteeToken;
  /// full（完整备份）/ progress（仅复习进度）。
  final String scope;
  /// 启动后自动合并对端并保存本机一次（仅对不需要手选文件的介质有效）。
  final bool autoSync;
  /// 仅进度包按「自上次推送以来的变化」打包（没有基线时退回全量）。
  final bool incremental;
  /// 口令是否已存进系统安全存储（只有用户主动开启自动同步才会存）。
  final bool hasStoredPassphrase;
  final DateTime? lastSyncAt;
  final String? lastPeerName;

  bool get hasWebDav => webdavUrl.trim().isNotEmpty && webdavUser.trim().isNotEmpty && webdavPassword.isNotEmpty;
  bool get hasGithub => githubRepo.trim().isNotEmpty && githubToken.isNotEmpty;
  bool get hasGitee => giteeRepo.trim().isNotEmpty && giteeToken.isNotEmpty;

  /// 页面展示用：密码只露最后 2 位。
  String get maskedWebDavPassword {
    if (webdavPassword.isEmpty) return '';
    if (webdavPassword.length <= 2) return '••';
    return '••••${webdavPassword.substring(webdavPassword.length - 2)}';
  }

  SyncSettings copyWith({
    String? deviceName,
    String? medium,
    String? webdavUrl,
    String? webdavUser,
    String? webdavPassword,
    String? githubRepo,
    String? githubBranch,
    String? githubDirectory,
    String? githubToken,
    String? giteeRepo,
    String? giteeBranch,
    String? giteeDirectory,
    String? giteeToken,
    String? scope,
    bool? autoSync,
    bool? incremental,
    bool? hasStoredPassphrase,
    DateTime? lastSyncAt,
    String? lastPeerName,
  }) =>
      SyncSettings(
        deviceId: deviceId,
        deviceName: deviceName ?? this.deviceName,
        medium: medium ?? this.medium,
        webdavUrl: webdavUrl ?? this.webdavUrl,
        webdavUser: webdavUser ?? this.webdavUser,
        webdavPassword: webdavPassword ?? this.webdavPassword,
        githubRepo: githubRepo ?? this.githubRepo,
        githubBranch: githubBranch ?? this.githubBranch,
        githubDirectory: githubDirectory ?? this.githubDirectory,
        githubToken: githubToken ?? this.githubToken,
        giteeRepo: giteeRepo ?? this.giteeRepo,
        giteeBranch: giteeBranch ?? this.giteeBranch,
        giteeDirectory: giteeDirectory ?? this.giteeDirectory,
        giteeToken: giteeToken ?? this.giteeToken,
        scope: scope ?? this.scope,
        autoSync: autoSync ?? this.autoSync,
        incremental: incremental ?? this.incremental,
        hasStoredPassphrase: hasStoredPassphrase ?? this.hasStoredPassphrase,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastPeerName: lastPeerName ?? this.lastPeerName,
      );
}

class SyncSettingsRepository {
  SyncSettingsRepository(this._db, {SyncSecretStore? secrets})
    : _secrets = secrets ?? SecureSyncSecretStore();

  final AppDatabase _db;
  final SyncSecretStore _secrets;

  static const _deviceIdKey = 'sync_device_id';
  static const _deviceNameKey = 'sync_device_name';
  static const _mediumKey = 'sync_medium';
  static const _webdavUrlKey = 'sync_webdav_url';
  static const _webdavUserKey = 'sync_webdav_user';
  static const _webdavPasswordKey = 'sync_webdav_password';
  static const _githubRepoKey = 'sync_github_repo';
  static const _githubBranchKey = 'sync_github_branch';
  static const _githubDirectoryKey = 'sync_github_directory';
  static const _giteeRepoKey = 'sync_gitee_repo';
  static const _giteeBranchKey = 'sync_gitee_branch';
  static const _giteeDirectoryKey = 'sync_gitee_directory';
  static const _scopeKey = 'sync_scope';
  static const _autoSyncKey = 'sync_auto_sync';
  static const _incrementalKey = 'sync_incremental';
  static const _pushStateKey = syncPushStateKey;
  static const _lastSyncKey = 'sync_last_at';
  static const _lastPeerKey = 'sync_last_peer';

  Future<SyncSettings> load() async {
    final rows = await _db.customSelect('SELECT key, value FROM app_settings').get();
    final values = <String, String>{
      for (final row in rows) row.read<String>('key'): row.read<String>('value'),
    };
    final lastRaw = values[_lastSyncKey];
    // 密码优先从 secure storage 读；旧版本留在 app_settings 里的明文密码
    // 首读迁移到 secure storage 并从库里清掉（迁移失败时退回旧值，功能不坏）。
    var password = await _readPasswordSafe();
    final githubToken = await _readHostTokenSafe('github');
    final giteeToken = await _readHostTokenSafe('gitee');
    final storedPassphrase = await _readPassphraseSafe();
    final legacy = values[_webdavPasswordKey];
    if (password == null && legacy != null && legacy.isNotEmpty) {
      password = legacy;
      try {
        await _secrets.saveWebDavPassword(legacy);
        await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: _webdavPasswordKey, value: ''),
        );
      } catch (_) {
        // 有意降级：安全存储不可用时密码暂留旧列，不阻断读取；下次再试。
      }
    }
    return SyncSettings(
      deviceId: values[_deviceIdKey] ?? '',
      deviceName: values[_deviceNameKey] ?? '本机',
      medium: values[_mediumKey] ?? 'saf',
      webdavUrl: values[_webdavUrlKey] ?? '',
      webdavUser: values[_webdavUserKey] ?? '',
      webdavPassword: password ?? '',
      githubRepo: values[_githubRepoKey] ?? '',
      githubBranch: values[_githubBranchKey] ?? 'main',
      githubDirectory: values[_githubDirectoryKey] ?? '',
      githubToken: githubToken ?? '',
      giteeRepo: values[_giteeRepoKey] ?? '',
      giteeBranch: values[_giteeBranchKey] ?? 'master',
      giteeDirectory: values[_giteeDirectoryKey] ?? '',
      giteeToken: giteeToken ?? '',
      scope: values[_scopeKey] == syncScopeProgress
          ? syncScopeProgress
          : syncScopeFull,
      autoSync: values[_autoSyncKey] == 'true',
      incremental: values[_incrementalKey] == 'true',
      hasStoredPassphrase:
          storedPassphrase != null && storedPassphrase.trim().length >= 6,
      lastSyncAt: lastRaw == null ? null : DateTime.tryParse(lastRaw)?.toLocal(),
      lastPeerName: values[_lastPeerKey],
    );
  }

  /// 首次读取时生成稳定设备 ID（UUID v4），写回后复用。
  ///
  /// 旧版本只写设备 ID、不写设备名，两端都显示「本机」时分不清对端；
  /// 这里为缺失设备名的设备补一个基于 ID 的默认名，已有名字不动。
  Future<String> ensureDeviceId() async {
    final current = await load();
    if (current.deviceId.isNotEmpty) {
      await _backfillDeviceName(current.deviceId);
      return current.deviceId;
    }
    final id = const Uuid().v4();
    await _put(_deviceIdKey, id);
    await _backfillDeviceName(id);
    return id;
  }

  /// 设备名默认值：取设备 ID 前 4 位十六进制（如「设备-1A2B」）。
  static String defaultDeviceNameFor(String deviceId) {
    final hex = deviceId.replaceAll('-', '').toUpperCase();
    if (hex.isEmpty) return '本机';
    final short = hex.length > 4 ? hex.substring(0, 4) : hex;
    return '设备-$short';
  }

  Future<void> _backfillDeviceName(String deviceId) async {
    final rows = await _db
        .customSelect(
          'SELECT value FROM app_settings WHERE key = ?',
          variables: [Variable.withString(_deviceNameKey)],
        )
        .get();
    final saved = rows.isEmpty ? '' : rows.single.read<String>('value').trim();
    if (saved.isNotEmpty) return;
    await _put(_deviceNameKey, defaultDeviceNameFor(deviceId));
  }

  Future<void> saveMedium(String medium) => _put(_mediumKey, medium);

  Future<void> saveScope(String scope) => _put(
    _scopeKey,
    scope == syncScopeProgress ? syncScopeProgress : syncScopeFull,
  );

  Future<void> saveIncremental(bool enabled) =>
      _put(_incrementalKey, enabled ? 'true' : 'false');

  /// 打开自动同步时必须把口令存进安全存储；关闭自动同步时一并清掉口令。
  Future<void> saveAutoSync(bool enabled, {String? passphrase}) async {
    if (!enabled) {
      await _put(_autoSyncKey, 'false');
      // 关闭自动同步后口令不再留在安全存储里，避免「关了还在」的误解。
      await _clearPassphraseSafe();
      return;
    }
    final trimmed = passphrase?.trim() ?? '';
    if (trimmed.length < 6) {
      throw ArgumentError('开启自动同步需要至少 6 位的同步口令');
    }
    await _secrets.savePassphrase(trimmed);
    await _put(_autoSyncKey, 'true');
  }

  Future<String?> readStoredPassphrase() => _readPassphraseSafe();

  /// 增量同步的推送状态（基线 / 待确认 / 对端确认）。读失败按空状态处理。
  Future<SyncPushState> readPushState() async {
    final rows = await _db.customSelect(
      'SELECT value FROM app_settings WHERE key = ?',
      variables: [Variable.withString(_pushStateKey)],
    ).get();
    if (rows.isEmpty) return SyncPushState.empty;
    return SyncPushState.tryDecode(rows.single.read<String>('value'));
  }

  Future<void> savePushState(SyncPushState state) =>
      _put(_pushStateKey, state.encode());

  Future<void> saveStoredPassphrase(String passphrase) async {
    final trimmed = passphrase.trim();
    if (trimmed.length < 6) {
      throw ArgumentError('同步口令至少 6 位');
    }
    await _secrets.savePassphrase(trimmed);
  }

  Future<void> clearStoredPassphrase() => _clearPassphraseSafe();

  Future<void> saveWebDav({required String url, required String user, required String password}) async {
    await _put(_webdavUrlKey, url.trim());
    await _put(_webdavUserKey, user.trim());
    await _secrets.saveWebDavPassword(password);
    // 明文列永远清空：即使旧版本写过，也不再留任何密码在 SQLite 里。
    await _put(_webdavPasswordKey, '');
  }

  Future<void> clearWebDav() async {
    await _put(_webdavUrlKey, '');
    await _put(_webdavUserKey, '');
    await _put(_webdavPasswordKey, '');
    await _secrets.clearWebDavPassword();
  }

  Future<void> saveGithub({
    required String repo,
    required String branch,
    required String directory,
    required String token,
  }) async {
    await _put(_githubRepoKey, repo.trim());
    await _put(_githubBranchKey, branch.trim().isEmpty ? 'main' : branch.trim());
    await _put(_githubDirectoryKey, directory.trim());
    await _secrets.saveHostToken('github', token);
  }

  Future<void> clearGithub() async {
    await _put(_githubRepoKey, '');
    await _put(_githubBranchKey, 'main');
    await _put(_githubDirectoryKey, '');
    await _secrets.clearHostToken('github');
  }

  Future<void> saveGitee({
    required String repo,
    required String branch,
    required String directory,
    required String token,
  }) async {
    await _put(_giteeRepoKey, repo.trim());
    await _put(_giteeBranchKey, branch.trim().isEmpty ? 'master' : branch.trim());
    await _put(_giteeDirectoryKey, directory.trim());
    await _secrets.saveHostToken('gitee', token);
  }

  Future<void> clearGitee() async {
    await _put(_giteeRepoKey, '');
    await _put(_giteeBranchKey, 'master');
    await _put(_giteeDirectoryKey, '');
    await _secrets.clearHostToken('gitee');
  }

  Future<void> saveDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) {
      await _put(_deviceNameKey, trimmed);
      return;
    }
    final current = await load();
    await _put(_deviceNameKey, defaultDeviceNameFor(current.deviceId));
  }

  Future<void> markSynced(DateTime at, {String? peerName}) async {
    await _put(_lastSyncKey, at.toUtc().toIso8601String());
    if (peerName != null && peerName.isNotEmpty) {
      await _put(_lastPeerKey, peerName);
    }
  }

  Future<void> _put(String key, String value) =>
      _db.into(_db.appSettings).insertOnConflictUpdate(AppSettingsCompanion.insert(key: key, value: value));

  Future<String?> _readPasswordSafe() async {
    try {
      return await _secrets.readWebDavPassword();
    } catch (_) {
      // 有意降级：安全存储读取失败按「没有已存密码」处理，用户可重填。
      return null;
    }
  }

  Future<String?> _readHostTokenSafe(String host) async {
    try {
      return await _secrets.readHostToken(host);
    } catch (_) {
      // 有意降级：安全存储读取失败按「没有已存 Token」处理，用户可重填。
      return null;
    }
  }

  Future<String?> _readPassphraseSafe() async {
    try {
      return await _secrets.readPassphrase();
    } catch (_) {
      // 有意降级：安全存储不可用时按「没有存过口令」处理，自动同步不执行。
      return null;
    }
  }

  Future<void> _clearPassphraseSafe() async {
    try {
      await _secrets.clearPassphrase();
    } catch (_) {
      // 清不掉也不阻断关闭开关；下次打开仍以开关为准。
    }
  }
}
