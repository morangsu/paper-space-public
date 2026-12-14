import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' hide ZstdCodec;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 备份包（v3.1.1，备份格式 4）的落盘形态。
///
/// 为什么不是单文件 JSON：
/// 图片是独立文件（应用私有目录下的 media/），base64 塞进 JSON 会让包体膨胀 33%，
/// 100 张图就几十 MB。改成 zip 后图片按原字节存放，增量只在图片本身。
///
/// 包内结构（固定，供恢复侧按名查找）：
///
///     data.json        —— 和 format 3 完全一样的 JSON（图片字段存 media:<name>）
///     media/<name>     —— 图片原文件，名字与字段里的引用一一对应
///     manifest.txt     —— 明文里写明格式与条目数，给非本 App 的解压工具看
///
/// 备份（本地导出/换机恢复）走这里；同步仍然只传 data.json 那一个加密文本，
/// **图片不进同步**（契约 §10.5）：跨设备同步过来的卡引用不到图，
/// 渲染层会显示「图片加载失败」，这是已知且已确认的取舍。
class BackupBundle {
  const BackupBundle({required this.json, required this.media});

  /// 备份 payload（与 format 3 的 JSON 结构一致）。
  final Map<String, dynamic> json;

  /// 图片文件名 -> 字节。键是不带 media: 前缀的相对文件名。
  final Map<String, Uint8List> media;

  int get mediaCount => media.length;
}

/// 备份文件名后缀。刻意不用 .zip：
/// 解压工具不会自作主张把它当「空 zip」打开，也不会被某些云盘改写。
const String backupBundleExtension = '.paperbak';

/// 打包成 zip 字节。**不写盘**，便于测试与复用。
Uint8List buildBundleBytes(BackupBundle bundle) {
  final archive = Archive();
  final mediaNames = bundle.media.keys.toList()..sort();

  final header = <String, dynamic>{
    'format': 'paper_space.bundle',
    'bundle_version': 1,
    'media_count': mediaNames.length,
    'json': 'data.json',
    'media_dir': 'media',
  };
  final manifestText = const JsonEncoder.withIndent('  ').convert(header);
  _add(archive, 'manifest.txt', utf8.encode(manifestText));

  final jsonText = const JsonEncoder.withIndent('  ').convert(bundle.json);
  _add(archive, 'data.json', utf8.encode(jsonText));

  for (final name in mediaNames) {
    _add(archive, 'media/$name', bundle.media[name]!);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void _add(Archive archive, String name, List<int> bytes) {
  archive.addFile(ArchiveFile(name, bytes.length, bytes));
}

/// 解压上限沿用导入侧的规矩（单条目 50MB / 总量 200MB），
/// 避免恶意包把内存吃光。
const int _maxEntryBytes = 50 * 1024 * 1024;
const int _maxTotalBytes = 200 * 1024 * 1024;

/// 解析备份包字节。
///
/// 兼容两种输入：
/// - 新包（format 4）：zip 里找 data.json + media/
/// - 旧包（format 2/3）：纯 JSON 文件，直接按 JSON 读，media 为空
BackupBundle parseBundleBytes(Uint8List raw) {
  // 先按纯 JSON 试一次：旧包就是这个样子。
  if (_looksLikeJson(raw)) {
    final decoded = jsonDecode(utf8.decode(raw));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('备份文件不是 JSON 对象');
    }
    return BackupBundle(json: decoded, media: const {});
  }

  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(raw);
  } catch (e) {
    throw FormatException('既不是 JSON 也不是有效的备份包：$e');
  }

  Map<String, dynamic>? json;
  final media = <String, Uint8List>{};
  var total = 0;
  for (final file in archive.files) {
    if (!file.isFile) continue;
    final name = file.name.replaceAll('\\', '/');
    if (name.contains('..')) {
      throw const FormatException('备份包含非法路径（路径穿越），已拒绝');
    }
    if (file.size > _maxEntryBytes) {
      throw FormatException('条目 $name 超过 50MB 上限');
    }
    total += file.size;
    if (total > _maxTotalBytes) {
      throw const FormatException('备份包解压总量超过 200MB 上限，已中止');
    }
    final bytes = file.content as List<int>;
    if (name == 'data.json') {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('备份包里的 data.json 不是 JSON 对象');
      }
      json = decoded;
    } else if (name.startsWith('media/')) {
      final base = p.basename(name);
      if (base.isEmpty) continue;
      media[base] = Uint8List.fromList(bytes);
    }
  }
  if (json == null) {
    throw const FormatException('备份包里没有 data.json');
  }
  return BackupBundle(json: json, media: media);
}

bool _looksLikeJson(Uint8List raw) {
  for (final b in raw) {
    if (b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D) continue;
    // 跳过 UTF-8 BOM 的前两个高位字节。
    if (b == 0xEF || b == 0xBB || b == 0xBF) continue;
    return b == 0x7B; // '{'
  }
  return false;
}

/// 写成一个文件并返回路径。放在应用私有目录的 exports/ 下。
Future<File> writeBundleFile(
  Uint8List bytes, {
  String prefix = 'paper-space',
}) async {
  final dir = await getApplicationSupportDirectory();
  final outDir = Directory(p.join(dir.path, 'exports'));
  if (!await outDir.exists()) {
    await outDir.create(recursive: true);
  }
  final stamp = DateTime.now()
      .toUtc()
      .toIso8601String()
      .replaceAll(':', '')
      .split('.')
      .first;
  final file = File(p.join(outDir.path, '$prefix-$stamp$backupBundleExtension'));
  await file.writeAsBytes(bytes, flush: true);
  return file;
}
