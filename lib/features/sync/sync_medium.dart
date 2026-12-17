import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'folder_sync_provider.dart';
import 'host_sync_models.dart';
import 'host_sync_provider.dart';
import 'saf_file_sync_provider.dart';
import 'sync_provider.dart';
import 'sync_settings.dart';
import 'webdav_sync_provider.dart';

/// 三种介质：同步文件（SAF）/ 同步文件夹（应用专属目录）/ WebDAV。
const String mediumSaf = 'saf';
const String mediumFolder = 'folder';
const String mediumWebDav = 'webdav';
const String mediumGithub = 'github';
const String mediumGitee = 'gitee';

/// 应用专属同步目录：优先外置应用目录 files/sync（Android 上即
/// Android/data/<包名>/files/sync，USB/MTP 能看到），桌面端退化为应用支持目录。
///
/// 不需要任何存储权限、dart:io 直接可读写；想放到任意网盘目录就走 WebDAV，
/// 想放到用户自选文件就用 SAF 文件模式。
Future<Directory> syncFolderDirectory() async {
  Directory base;
  try {
    base = await getExternalStorageDirectory() ?? await getApplicationSupportDirectory();
  } on UnsupportedError {
    base = await getApplicationSupportDirectory();
  }
  final dir = Directory(p.join(base.path, 'sync'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// 按设置挑一个介质。folder 模式每次都用当前的应用专属目录（路径可复制给别人看）。
Future<SyncProvider> providerFor(SyncSettings settings) async {
  switch (settings.medium) {
    case mediumFolder:
      final dir = await syncFolderDirectory();
      return FolderSyncProvider(directoryPath: dir.path);
    case mediumWebDav:
      return WebDavSyncProvider(
        config: WebDavConfig(
          baseUrl: settings.webdavUrl,
          username: settings.webdavUser,
          password: settings.webdavPassword,
        ),
      );
    case mediumGithub:
      return HostSyncProvider(
        config: HostSyncConfig(
          host: syncHostGithub,
          repo: settings.githubRepo,
          branch: settings.githubBranch,
          directory: settings.githubDirectory,
          token: settings.githubToken,
        ),
      );
    case mediumGitee:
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
      return const SafFileSyncProvider();
  }
}
