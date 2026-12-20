import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 媒体文件（v3.1.1 图片，v3.2 音频）的落盘与寻址。
///
/// 设计取舍：**只存相对路径**，不存绝对路径。
/// iOS/Android 的应用目录在升级、迁移后会变，存绝对路径等于把卡片的图弄丢。
/// 目录结构：
///
///     <appSupport>/media/<hash>.<ext>
///
/// 用内容 hash 做文件名：同一张图被多张卡引用时只存一份，
/// 也让「是不是同一张图」可以直接比对路径。
class MediaStore {
  MediaStore({Directory? root}) : _rootOverride = root;

  final Directory? _rootOverride;
  Directory? _resolved;

  /// fields_json 里存的前缀；渲染层据此判断「这是不是一个媒体引用」。
  static const scheme = 'media:';

  static bool isMediaRef(String value) => value.startsWith(scheme);

  /// 从字段值取出相对文件名（不是 media: 引用则返回 null）。
  ///
  /// 只接受 media 目录内的单层文件名；拒绝 `../`、绝对路径和分隔符，
  /// 避免导入/恢复/同步来的 `media:../...` 读到或删到应用私有目录里的其他文件。
  static String? refToName(String value) {
    if (!isMediaRef(value)) return null;
    final name = value.substring(scheme.length);
    return isSafeMediaName(name) ? name : null;
  }

  static bool isSafeMediaName(String name) {
    if (name.isEmpty || name == '.' || name == '..') return false;
    if (name.contains('/') || name.contains('\\') || name.contains('\x00')) {
      return false;
    }
    return true;
  }

  Future<Directory> _mediaDir() async {
    final cached = _resolved;
    if (cached != null) return cached;
    final base = _rootOverride ?? await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'media'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _resolved = dir;
    return dir;
  }

  /// 把一个外部文件（相册/拍照结果）复制进应用私有目录，返回可存库的引用值。
  ///
  /// **复制而不是移动**：选择器给的临时文件随时可能被系统清掉，
  /// 而用户的原图还在相册里，我们不该动它。
  Future<String> import(String sourcePath) async {
    final dir = await _mediaDir();
    final source = File(sourcePath);
    final ext = p.extension(sourcePath).toLowerCase().isEmpty
        ? '.jpg'
        : p.extension(sourcePath).toLowerCase();
    final bytes = await source.readAsBytes();
    // 内容 hash：同一张图重复导入只占一份空间。
    final name = _hashOf(bytes) + ext;
    final target = File(p.join(dir.path, name));
    if (!await target.exists()) {
      await target.writeAsBytes(bytes, flush: true);
    }
    return scheme + name;
  }

  /// 按备份里的原文件名写回（恢复用）。
  ///
  /// 备份包里的图片名就是引用值里的那一段，
  /// 所以直接按名落盘即可让库里的 `media:<name>` 原样生效，不需要重算 hash。
  Future<void> writeNamed(String name, List<int> bytes) async {
    if (!isSafeMediaName(name)) return;
    final dir = await _mediaDir();
    final target = File(p.join(dir.path, name));
    if (await target.exists()) return;
    await target.writeAsBytes(bytes, flush: true);
  }

  /// 目录里全部媒体文件的字节（备份打包用）。
  Future<Map<String, List<int>>> readAll() async {
    final dir = await _mediaDir();
    if (!await dir.exists()) return const {};
    final out = <String, List<int>>{};
    for (final entity in dir.listSync()) {
      if (entity is File) {
        out[p.basename(entity.path)] = await entity.readAsBytes();
      }
    }
    return out;
  }

  /// 把引用值还原成可显示的文件。文件不存在时返回 null（渲染层显示失败态）。
  Future<File?> resolve(String value) async {
    final name = refToName(value);
    if (name == null) return null;
    final dir = await _mediaDir();
    final file = File(p.join(dir.path, name));
    return await file.exists() ? file : null;
  }

  /// 删除一个媒体文件。调用方负责确认没有别的卡还在引用。
  Future<void> delete(String value) async {
    final name = refToName(value);
    if (name == null) return;
    final dir = await _mediaDir();
    final file = File(p.join(dir.path, name));
    if (await file.exists()) await file.delete();
  }

  /// 目录里全部文件名（备份导出用）。
  Future<List<String>> listNames() async {
    final dir = await _mediaDir();
    if (!await dir.exists()) return const [];
    return [
      for (final entity in dir.listSync())
        if (entity is File) p.basename(entity.path),
    ];
  }

  /// FNV-1a 32 位：够用来做文件名去重，不用于安全用途。
  ///
  /// 不用 crypto 的 sha256：这里是纯本地文件命名，没必要为它多算一遍大文件。
  static String _hashOf(List<int> bytes) {
    var hash = 0x811c9dc5;
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    final hex = hash.toRadixString(16).padLeft(8, '0');
    // 加长度前缀，进一步降低碰撞概率。
    return '$hex-${bytes.length.toRadixString(16)}';
  }
}
