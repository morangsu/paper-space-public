import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'practice_models.dart';

class PracticeStoreException implements Exception {
  const PracticeStoreException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 刷题数据持久化抽象。测试可替换为内存实现。
abstract interface class PracticeStore {
  Future<PracticeData> load();
  Future<void> save(PracticeData data);
}

/// 独立文件存储：应用支持目录下的 practice_v1.json。
///
/// 不写现有 Drift 数据库，不改变 schema，也不参与同步/备份。
class FilePracticeStore implements PracticeStore {
  FilePracticeStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;

  Future<File> _file() async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, 'practice_v1.json'));
  }

  @override
  Future<PracticeData> load() async {
    final file = await _file();
    if (!await file.exists()) return PracticeData.empty;
    try {
      final text = await file.readAsString();
      if (text.trim().isEmpty) return PracticeData.empty;
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw const FormatException('顶层不是对象');
      }
      return PracticeData.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException catch (e) {
      throw PracticeStoreException('刷题数据文件损坏：${e.message}');
    } on FileSystemException catch (e) {
      throw PracticeStoreException('读取刷题数据失败：${e.message}');
    }
  }

  @override
  Future<void> save(PracticeData data) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    try {
      await tmp.writeAsString(encodablePracticeData(data), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
    } on FileSystemException catch (e) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      throw PracticeStoreException('保存刷题数据失败：${e.message}');
    }
  }
}

String encodablePracticeData(PracticeData data) =>
    const JsonEncoder.withIndent('  ').convert(data.toJson());

class MemoryPracticeStore implements PracticeStore {
  MemoryPracticeStore([PracticeData? initial])
    : _data = initial ?? PracticeData.empty;

  PracticeData _data;

  @override
  Future<PracticeData> load() async => _data;

  @override
  Future<void> save(PracticeData data) async {
    _data = data;
  }
}
