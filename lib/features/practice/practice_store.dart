import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'practice_ai_answer.dart';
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

  /// 本机 AI 回答缓存（不进入刷题同步包，也不进入刷题备份 JSON）。
  Future<Map<String, PracticeAiAnswer>> loadAiAnswers();

  Future<void> saveAiAnswers(Map<String, PracticeAiAnswer> answers);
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

  Future<PracticeData> _read(File file) async {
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
  Future<PracticeData> load() async {
    final file = await _file();
    final backup = File('${file.path}.bak');
    if (!await file.exists()) {
      if (await backup.exists()) return _read(backup);
      return PracticeData.empty;
    }
    try {
      return await _read(file);
    } on PracticeStoreException {
      // 主文件损坏时尝试最近一次成功保存前的备份。
      if (!await backup.exists()) rethrow;
      final data = await _read(backup);
      try {
        await backup.copy(file.path);
      } catch (_) {}
      return data;
    }
  }

  @override
  Future<void> save(PracticeData data) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    final backup = File('${file.path}.bak');
    try {
      await tmp.writeAsString(encodablePracticeData(data), flush: true);
      if (await file.exists()) {
        if (await backup.exists()) await backup.delete();
        await file.copy(backup.path);
        await file.delete();
      }
      try {
        await tmp.rename(file.path);
      } catch (_) {
        // 改名失败时恢复刚才的备份，避免原数据丢失。
        if (!await file.exists() && await backup.exists()) {
          await backup.copy(file.path);
        }
        rethrow;
      }
      // 成功写入后把备份更新到最新，主文件损坏时可恢复到最后一次成功保存。
      try {
        if (await backup.exists()) await backup.delete();
        await file.copy(backup.path);
      } catch (_) {}
    } on FileSystemException catch (e) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      throw PracticeStoreException('保存刷题数据失败：${e.message}');
    }
  }

  Future<File> _aiAnswersFile() async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, 'practice_ai_answers_v1.json'));
  }

  @override
  Future<Map<String, PracticeAiAnswer>> loadAiAnswers() async {
    try {
      final file = await _aiAnswersFile();
      if (!await file.exists()) return <String, PracticeAiAnswer>{};
      final text = await file.readAsString();
      if (text.trim().isEmpty) return <String, PracticeAiAnswer>{};
      final decoded = jsonDecode(text);
      if (decoded is! Map) return <String, PracticeAiAnswer>{};
      final out = <String, PracticeAiAnswer>{};
      for (final entry in decoded.entries) {
        if (entry.value is! Map) continue;
        try {
          out['${entry.key}'] = PracticeAiAnswer.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        } on Object {
          // 单条缓存损坏时忽略，不阻断刷题。
        }
      }
      return out;
    } on Object {
      return <String, PracticeAiAnswer>{};
    }
  }

  @override
  Future<void> saveAiAnswers(Map<String, PracticeAiAnswer> answers) async {
    final file = await _aiAnswersFile();
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    try {
      await tmp.writeAsString(
        jsonEncode({
          for (final entry in answers.entries) entry.key: entry.value.toJson(),
        }),
        flush: true,
      );
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    } on FileSystemException catch (e) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      throw PracticeStoreException('保存 AI 回答缓存失败：${e.message}');
    }
  }
}

String encodablePracticeData(PracticeData data) =>
    const JsonEncoder.withIndent('  ').convert(data.toJson());

class MemoryPracticeStore implements PracticeStore {
  MemoryPracticeStore([PracticeData? initial])
    : _data = initial ?? PracticeData.empty;

  PracticeData _data;
  final Map<String, PracticeAiAnswer> _aiAnswers = <String, PracticeAiAnswer>{};

  @override
  Future<PracticeData> load() async => _data;

  @override
  Future<void> save(PracticeData data) async {
    _data = data;
  }

  @override
  Future<Map<String, PracticeAiAnswer>> loadAiAnswers() async =>
      Map<String, PracticeAiAnswer>.from(_aiAnswers);

  @override
  Future<void> saveAiAnswers(Map<String, PracticeAiAnswer> answers) async {
    _aiAnswers
      ..clear()
      ..addAll(answers);
  }
}
