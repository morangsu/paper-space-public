import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 云端/离线朗读音频缓存。
///
/// 只存合成后的音频，不存 Key，也不进入备份/同步；系统引擎不需要缓存。
/// 缓存按写入时间保留在总大小上限内，避免长期使用无限增长。
class TtsAudioCache {
  TtsAudioCache({
    Future<Directory> Function()? baseDirectory,
    this.maxBytes = defaultMaxBytes,
  }) : _baseDirectory = baseDirectory; // ignore: prefer_initializing_formals

  final Future<Directory> Function()? _baseDirectory;

  /// 默认最多保留 64 MB；超出时从最旧文件开始删除。
  static const int defaultMaxBytes = 64 * 1024 * 1024;

  final int maxBytes;

  Future<Directory> _cacheDirectory() async {
    final base = await (_baseDirectory?.call() ?? getTemporaryDirectory());
    return Directory(p.join(base.path, 'tts_cache'));
  }

  static String keyFor({
    required String engine,
    required String text,
    required String voice,
    required String locale,
    required double rate,
    required int speakerId,
  }) {
    final source = [
      'tts-v1',
      engine,
      voice,
      locale,
      rate.toStringAsFixed(2),
      '$speakerId',
      text,
    ].join('\u0001');
    return sha256.convert(utf8.encode(source)).toString();
  }

  Future<File?> find(String key, String extension) async {
    final dir = await _cacheDirectory();
    final file = File(p.join(dir.path, '$key.$extension'));
    return await file.exists() ? file : null;
  }

  Future<File> write(String key, String extension, Uint8List bytes) async {
    final dir = await _cacheDirectory();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, '$key.$extension'));
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    if (await file.exists()) await file.delete();
    await temp.rename(file.path);
    await _prune(keepPath: file.path);
    return file;
  }

  Future<void> _prune({required String keepPath}) async {
    if (maxBytes <= 0) return;
    try {
      final dir = await _cacheDirectory();
      if (!await dir.exists()) return;
      final entries = <({File file, int size, DateTime modified})>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final stat = await entity.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        entries.add((file: entity, size: stat.size, modified: stat.modified));
      }
      var total = entries.fold<int>(0, (sum, item) => sum + item.size);
      if (total <= maxBytes) return;
      entries.sort((a, b) {
        final byTime = a.modified.compareTo(b.modified);
        if (byTime != 0) return byTime;
        return a.file.path.compareTo(b.file.path);
      });
      for (final item in entries) {
        if (total <= maxBytes) break;
        if (item.file.path == keepPath) continue;
        try {
          await item.file.delete();
          total -= item.size;
        } on FileSystemException {
          // 有意降级：清理失败不影响刚写入的音频播放，下次再清理。
        }
      }
    } on FileSystemException {
      // 有意降级：缓存裁剪失败不影响朗读；文件仍在，下次写入再试。
    }
  }

  Future<void> clear() async {
    final dir = await _cacheDirectory();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
