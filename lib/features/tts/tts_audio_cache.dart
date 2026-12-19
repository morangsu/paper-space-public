import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 云端/离线朗读音频缓存。
///
/// 只存合成后的音频，不存 Key，也不进入备份/同步；系统引擎不需要缓存。
class TtsAudioCache {
  TtsAudioCache({Future<Directory> Function()? baseDirectory})
    : _baseDirectory = baseDirectory; // ignore: prefer_initializing_formals

  final Future<Directory> Function()? _baseDirectory;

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
    return file;
  }

  Future<void> clear() async {
    final dir = await _cacheDirectory();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
