import 'package:uuid/uuid.dart';

import 'practice_database.dart';
import 'practice_sync_secret_store.dart';

/// 刷题同步的中性配置（非凭据）。
///
/// 凭据（WebDAV 密码 / GitHub Token / Gitee Token）只进系统安全存储，
/// 不进这份模型、不进刷题同步包，也不随刷题备份 JSON 走。
class PracticeSyncSettings {
  const PracticeSyncSettings({
    this.medium = 'webdav',
    this.webdavUrl = '',
    this.webdavUser = '',
    this.webdavPassword = '',
    this.webdavDirectory = 'paper_space_practice',
    this.githubRepo = '',
    this.githubBranch = 'main',
    this.githubDirectory = 'practice',
    this.githubToken = '',
    this.giteeRepo = '',
    this.giteeBranch = 'master',
    this.giteeDirectory = 'practice',
    this.giteeToken = '',
    this.deviceId = '',
    this.deviceName = '',
    this.lastSyncAt,
    this.lastPeerName,
  });

  final String medium;
  final String webdavUrl;
  final String webdavUser;
  final String webdavPassword;
  final String webdavDirectory;
  final String githubRepo;
  final String githubBranch;
  final String githubDirectory;
  final String githubToken;
  final String giteeRepo;
  final String giteeBranch;
  final String giteeDirectory;
  final String giteeToken;
  final String deviceId;
  final String deviceName;
  final DateTime? lastSyncAt;
  final String? lastPeerName;

  bool get hasWebDav =>
      webdavUrl.trim().isNotEmpty &&
      webdavUser.trim().isNotEmpty &&
      webdavPassword.isNotEmpty;
  bool get hasGithub => githubRepo.trim().isNotEmpty && githubToken.isNotEmpty;
  bool get hasGitee => giteeRepo.trim().isNotEmpty && giteeToken.isNotEmpty;
}

/// 刷题同步配置仓储：非凭据写 `practice_meta`，凭据写独立安全存储。
class PracticeSyncSettingsRepository {
  PracticeSyncSettingsRepository(this._db, {PracticeSyncSecretStore? secrets})
    : _secrets = secrets ?? SecurePracticeSyncSecretStore();

  final PracticeDatabase _db;
  final PracticeSyncSecretStore _secrets;

  static const _prefix = 'practice_sync_';
  static const _mediumKey = '${_prefix}medium';
  static const _webdavUrlKey = '${_prefix}webdav_url';
  static const _webdavUserKey = '${_prefix}webdav_user';
  static const _webdavDirectoryKey = '${_prefix}webdav_directory';
  static const _githubRepoKey = '${_prefix}github_repo';
  static const _githubBranchKey = '${_prefix}github_branch';
  static const _githubDirectoryKey = '${_prefix}github_directory';
  static const _giteeRepoKey = '${_prefix}gitee_repo';
  static const _giteeBranchKey = '${_prefix}gitee_branch';
  static const _giteeDirectoryKey = '${_prefix}gitee_directory';
  static const _deviceIdKey = '${_prefix}device_id';
  static const _deviceNameKey = '${_prefix}device_name';
  static const _lastSyncKey = '${_prefix}last_sync_at';
  static const _lastPeerKey = '${_prefix}last_peer';

  Future<Map<String, String>> _readMeta() async {
    final rows = await _db.select(_db.practiceMetaRows).get();
    return {
      for (final row in rows)
        if (row.key.startsWith(_prefix)) row.key: row.value,
    };
  }

  Future<void> _put(String key, String value) async {
    await _db
        .into(_db.practiceMetaRows)
        .insertOnConflictUpdate(
          PracticeMetaRowsCompanion.insert(key: key, value: value),
        );
  }

  Future<void> _delete(String key) async {
    await (_db.delete(
      _db.practiceMetaRows,
    )..where((row) => row.key.equals(key))).go();
  }

  Future<PracticeSyncSettings> load() async {
    final values = await _readMeta();
    final password = await _readPasswordSafe();
    final githubToken = await _readHostTokenSafe('github');
    final giteeToken = await _readHostTokenSafe('gitee');
    final lastRaw = values[_lastSyncKey];
    final medium = values[_mediumKey];
    return PracticeSyncSettings(
      medium: switch (medium) {
        'folder' || 'github' || 'gitee' || 'webdav' => medium!,
        _ => 'webdav',
      },
      webdavUrl: values[_webdavUrlKey] ?? '',
      webdavUser: values[_webdavUserKey] ?? '',
      webdavPassword: password ?? '',
      webdavDirectory: _nonEmpty(
        values[_webdavDirectoryKey],
        'paper_space_practice',
      ),
      githubRepo: values[_githubRepoKey] ?? '',
      githubBranch: _nonEmpty(values[_githubBranchKey], 'main'),
      githubDirectory: _nonEmpty(values[_githubDirectoryKey], 'practice'),
      githubToken: githubToken ?? '',
      giteeRepo: values[_giteeRepoKey] ?? '',
      giteeBranch: _nonEmpty(values[_giteeBranchKey], 'master'),
      giteeDirectory: _nonEmpty(values[_giteeDirectoryKey], 'practice'),
      giteeToken: giteeToken ?? '',
      deviceId: values[_deviceIdKey] ?? '',
      deviceName: values[_deviceNameKey] ?? '',
      lastSyncAt: lastRaw == null
          ? null
          : DateTime.tryParse(lastRaw)?.toLocal(),
      lastPeerName: values[_lastPeerKey],
    );
  }

  String _nonEmpty(String? raw, String fallback) {
    final value = raw?.trim() ?? '';
    return value.isEmpty ? fallback : value;
  }

  Future<String?> _readPasswordSafe() async {
    try {
      return await _secrets.readWebDavPassword();
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readHostTokenSafe(String host) async {
    try {
      return await _secrets.readHostToken(host);
    } catch (_) {
      return null;
    }
  }

  static String defaultDeviceNameFor(String deviceId) {
    final hex = deviceId.replaceAll('-', '').toUpperCase();
    if (hex.isEmpty) return '本机';
    final short = hex.length > 4 ? hex.substring(0, 4) : hex;
    return '刷题设备-$short';
  }

  Future<String> ensureDeviceId() async {
    final current = await load();
    if (current.deviceId.isNotEmpty) {
      if (current.deviceName.trim().isEmpty) {
        await _put(_deviceNameKey, defaultDeviceNameFor(current.deviceId));
      }
      return current.deviceId;
    }
    final id = const Uuid().v4();
    await _put(_deviceIdKey, id);
    await _put(_deviceNameKey, defaultDeviceNameFor(id));
    return id;
  }

  Future<void> saveMedium(String medium) async {
    final allowed = {'webdav', 'github', 'gitee', 'folder'};
    await _put(_mediumKey, allowed.contains(medium) ? medium : 'webdav');
  }

  Future<void> saveWebDav({
    required String url,
    required String user,
    required String password,
    required String directory,
  }) async {
    await _put(_webdavUrlKey, url.trim());
    await _put(_webdavUserKey, user.trim());
    await _put(
      _webdavDirectoryKey,
      _nonEmpty(directory, 'paper_space_practice'),
    );
    await _secrets.saveWebDavPassword(password);
  }

  Future<void> saveGithub({
    required String repo,
    required String branch,
    required String directory,
    required String token,
  }) async {
    await _put(_githubRepoKey, repo.trim());
    await _put(_githubBranchKey, _nonEmpty(branch, 'main'));
    await _put(_githubDirectoryKey, _nonEmpty(directory, 'practice'));
    await _secrets.saveHostToken('github', token);
  }

  Future<void> saveGitee({
    required String repo,
    required String branch,
    required String directory,
    required String token,
  }) async {
    await _put(_giteeRepoKey, repo.trim());
    await _put(_giteeBranchKey, _nonEmpty(branch, 'master'));
    await _put(_giteeDirectoryKey, _nonEmpty(directory, 'practice'));
    await _secrets.saveHostToken('gitee', token);
  }

  Future<void> saveDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      final current = await load();
      await _put(_deviceNameKey, defaultDeviceNameFor(current.deviceId));
      return;
    }
    await _put(_deviceNameKey, trimmed);
  }

  Future<void> markSynced(DateTime at, {String? peerName}) async {
    await _put(_lastSyncKey, at.toUtc().toIso8601String());
    if (peerName != null && peerName.isNotEmpty) {
      await _put(_lastPeerKey, peerName);
    }
  }

  Future<void> clearLastPeer() async {
    await _delete(_lastPeerKey);
  }
}
