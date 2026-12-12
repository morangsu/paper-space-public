import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'sync_models.dart';
import 'sync_provider.dart';

/// SAF 文件式同步：Android/iOS 上「选一个文件读、另存一个文件写」。
///
/// 为什么不用文件夹：Android 11+ 的分区存储下，getDirectoryPath 拿到的路径
/// dart:io 往往写不进去（官方也已把它标记弃用），而文件级 SAF 是唯一不需要
/// 申请 MANAGE_EXTERNAL_STORAGE 就能落到用户网盘目录的路径。
///
/// 代价：每次同步由用户各选一次文件；换来的是零新依赖、任何支持 SAF 的网盘
/// （本地文件、Google Drive、OneDrive、坚果云…）都能当同步介质。
class SafFileSyncProvider implements SyncProvider {
  const SafFileSyncProvider();

  @override
  String get id => 'saf-file';

  @override
  String get label => '同步文件';

  @override
  Future<bool> isReady() async => true;

  @override
  Future<List<SyncStoredPackage>> readAll() async {
    final picked = await FilePicker.pickFile(
      type: FileType.any,
      dialogTitle: '选择对端的同步文件',
    );
    if (picked == null) return const [];
    final path = picked.path;
    if (path == null) {
      throw const SyncIoException('读不到所选文件（系统没有给出路径）');
    }
    final text = await File(path).readAsString();
    final info = SyncRemoteInfo.tryParse(text);
    if (info == null) {
      throw const SyncFormatException('选中的文件不是纸间同步包');
    }
    return [SyncStoredPackage(info: info, text: text)];
  }

  @override
  Future<void> writeLocal(String deviceId, String text) async {
    final uri = await FilePicker.saveFile(
      fileName: 'paper_space.$deviceId.sync.json',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
      dialogTitle: '保存本机同步包',
    );
    if (uri == null) {
      throw const SyncIoException('已取消保存，本机数据没有写出');
    }
  }
}
