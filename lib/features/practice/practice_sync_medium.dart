import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../sync/folder_sync_provider.dart';
import '../sync/host_sync_models.dart';
import '../sync/host_sync_provider.dart';
import '../sync/sync_provider.dart';
import '../sync/webdav_sync_provider.dart';
import 'practice_sync_settings.dart';

const String practiceMediumWebDav = 'webdav';
const String practiceMediumGithub = 'github';
const String practiceMediumGitee = 'gitee';
const String practiceMediumFolder = 'folder';

/// 刷题同步的本地文件夹：应用专属目录下独立 `practice_sync/`，
/// 与 FSRS 的 `sync/` 目录分开，避免两套同步包互相覆盖。
Future<Directory> practiceSyncFolderDirectory() async {
  Directory base;
  try {
    base =
        await getExternalStorageDirectory() ??
        await getApplicationSupportDirectory();
  } on UnsupportedError {
    base = await getApplicationSupportDirectory();
  }
  final dir = Directory(p.join(base.path, 'practice_sync'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// 按刷题自己的配置构造介质，不使用主同步的账号/仓库/目录。
Future<SyncProvider> practiceProviderFor(PracticeSyncSettings settings) async {
  switch (settings.medium) {
    case practiceMediumFolder:
      final dir = await practiceSyncFolderDirectory();
      return FolderSyncProvider(directoryPath: dir.path);
    case practiceMediumWebDav:
      return WebDavSyncProvider(
        config: WebDavConfig(
          baseUrl: settings.webdavUrl,
          username: settings.webdavUser,
          password: settings.webdavPassword,
          directory: settings.webdavDirectory.trim().isEmpty
              ? 'paper_space_practice'
              : settings.webdavDirectory.trim(),
        ),
      );
    case practiceMediumGithub:
      return HostSyncProvider(
        config: HostSyncConfig(
          host: syncHostGithub,
          repo: settings.githubRepo,
          branch: settings.githubBranch,
          directory: settings.githubDirectory,
          token: settings.githubToken,
        ),
      );
    case practiceMediumGitee:
      return HostSyncProvider(
        config: HostSyncConfig(
          host: syncHostGitee,
          repo: settings.giteeRepo,
          branch: settings.giteeBranch,
          directory: settings.giteeDirectory,
          token: settings.giteeToken,
        ),
      );
    default:
      throw const SyncIoException('不支持的刷题同步介质');
  }
}
