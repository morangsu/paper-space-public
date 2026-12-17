import 'dart:io';

import 'package:path/path.dart' as p;

import 'sync_models.dart';
import 'sync_provider.dart';

/// 文件夹同步：用户选一个目录（本机 / U 盘 / 云盘同步目录），App 每个设备各写一份包。
///
/// 选目录走 SAF（file_picker.getDirectoryPath），写入用 dart:io；没有网络、没有凭据。
class FolderSyncProvider implements SyncProvider, SyncAssetProvider {
  FolderSyncProvider({required this.directoryPath});

  final String directoryPath;

  static const String suffix = '.sync.json';

  @override
  String get id => 'folder';

  @override
  String get label => '同步文件夹';

  File fileFor(String deviceId) =>
      File(p.join(directoryPath, 'paper_space.$deviceId$suffix'));

  @override
  Future<bool> isReady() async {
    if (directoryPath.trim().isEmpty) return false;
    return Directory(directoryPath).exists();
  }

  @override
  Future<List<SyncStoredPackage>> readAll() async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) return const [];
    final packages = <SyncStoredPackage>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!name.startsWith('paper_space.') || !name.endsWith(suffix)) continue;
      String text;
      try {
        text = await entity.readAsString();
      } on FileSystemException {
        continue; // 读不了就当没有（可能是别的程序正在写）
      }
      final info = SyncRemoteInfo.tryParse(text);
      if (info == null) continue; // 坏包跳过，页面只在 report 里说一句
      packages.add(SyncStoredPackage(info: info, text: text));
    }
    packages.sort((a, b) => b.info.exportedAt.compareTo(a.info.exportedAt));
    return packages;
  }

  @override
  @override
  Future<bool> hasAsset(String name) async {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    return File(p.join(directoryPath, name)).exists();
  }

  @override
  Future<String?> readAsset(String name) async {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    final file = File(p.join(directoryPath, name));
    if (!await file.exists()) return null;
    try {
      return await file.readAsString();
    } on FileSystemException catch (e) {
      throw SyncIoException('读取刷题图片资产失败：${e.osError?.message ?? e.message}');
    }
  }

  @override
  Future<void> writeAsset(String name, String content) async {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      throw const SyncIoException('同步文件夹不存在，请重新选择');
    }
    final target = File(p.join(dir.path, name));
    final tmp = File('${target.path}.tmp');
    try {
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(target.path);
    } on FileSystemException catch (e) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } on FileSystemException {
          // 临时文件清不掉也不影响；下次写会覆盖。
        }
      }
      throw SyncIoException('写入刷题图片资产失败：${e.osError?.message ?? e.message}');
    }
  }

  @override
  Future<void> writeLocal(String deviceId, String text) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      throw const SyncIoException('同步文件夹不存在，请重新选择');
    }
    final target = fileFor(deviceId);
    // 先写临时文件再 rename：写一半断电不会留下半截包。
    final tmp = File('${target.path}.tmp');
    try {
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(target.path);
    } on FileSystemException catch (e) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } on FileSystemException {
          // 临时文件清不掉也不影响；下次写会覆盖。
        }
      }
      throw SyncIoException('写入同步文件失败：${e.osError?.message ?? e.message}');
    }
  }
}
