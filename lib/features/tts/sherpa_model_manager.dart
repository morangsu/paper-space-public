// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tts_models.dart';

/// 在后台 isolate 解压模型包：bzip2 解压 147MB→约 215MB 是 CPU 密集操作，
/// 放在 UI isolate 会阻塞主线程，真机上触发 ANR/闪退。
Future<void> _extractArchiveInIsolate(
  String archivePath,
  String outputPath,
  int maxSize,
) {
  return Isolate.run(() async {
    await extractFileToDisk(
      archivePath,
      outputPath,
      verify: true,
      maxSize: maxSize,
    );
  });
}

/// 下载取消令牌：UI 取消后，下载循环在下一个 chunk 边界停止并保留部分文件。
class TtsDownloadCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// 用户主动取消下载（区别于网络/校验失败；不按错误红字处理）。
class TtsDownloadCancelled extends TtsException {
  const TtsDownloadCancelled() : super('已取消模型下载');
}

/// 一个离线模型包的强校验清单。
///
/// 只接受清单里这一份官方包；镜像或用户导入的文件必须字节一致（SHA-256），
/// 避免执行来历不明的 ONNX 模型。
class SherpaModelSpec {
  const SherpaModelSpec({
    required this.id,
    required this.archiveName,
    required this.downloadUrl,
    required this.sha256,
    required this.sizeBytes,
    required this.topDirectory,
    required this.modelFile,
    required this.voicesFile,
    required this.tokensFile,
    required this.lexiconFiles,
    required this.espeakDataDirectory,
    this.mirrorUrls = const [],
  });

  final String id;
  final String archiveName;
  final String downloadUrl;
  final String sha256;
  final int sizeBytes;
  final String topDirectory;
  final String modelFile;
  final String voicesFile;
  final String tokensFile;
  final List<String> lexiconFiles;
  final String espeakDataDirectory;

  /// 内置镜像（按优先级）；都失败后才回退 [downloadUrl] 官方源。
  /// 所有候选都受同一份大小与 SHA-256 校验约束。
  final List<String> mirrorUrls;
}

/// Kokoro v1.1-zh int8：中文 + 英文，103 个音色，Apache-2.0。
///
/// 数值来自 k2-fsa/sherpa-onnx 的 tts-models release：
/// https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2
const kKokoroInt8ModelSpec = SherpaModelSpec(
  id: 'kokoro-int8-multi-lang-v1_1',
  archiveName: 'kokoro-int8-multi-lang-v1_1.tar.bz2',
  downloadUrl: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
  sha256: '259c9c8bc906d6078e4e0570421885dabb68b539c2f970fcbb890a58eeaf3e9c',
  sizeBytes: 147052523,
  topDirectory: 'kokoro-int8-multi-lang-v1_1',
  modelFile: 'model.int8.onnx',
  voicesFile: 'voices.bin',
  tokensFile: 'tokens.txt',
  lexiconFiles: ['lexicon-us-en.txt', 'lexicon-zh.txt'],
  espeakDataDirectory: 'espeak-ng-data',
  mirrorUrls: [
    'https://gh-proxy.com/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
    'https://ghproxy.net/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
    'https://gh-proxy.org/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
  ],
);

class SherpaModelStatus {
  const SherpaModelStatus({
    required this.installed,
    required this.directory,
    this.error,
  });

  final bool installed;
  final String directory;
  final String? error;
}

/// 模型安装目录：应用支持目录下的 `tts/models/<id>/`。
///
/// 模型不随 APK 打包；只有用户在朗读设置里点「下载模型」或「导入模型包」才落盘。
class SherpaModelManager {
  SherpaModelManager({
    this.spec = kKokoroInt8ModelSpec,
    http.Client? client,
    Future<Directory> Function()? supportDirectory,
    Future<int?> Function(Directory)? freeSpaceProvider,
  }) : _client = client,
       _supportDirectory = supportDirectory,
       _freeSpaceProvider = freeSpaceProvider;

  final SherpaModelSpec spec;
  final http.Client? _client;
  final Future<Directory> Function()? _supportDirectory;

  /// 测试注入；生产默认用 `df -Pk`，失败时返回 null 并跳过空间预检。
  final Future<int?> Function(Directory)? _freeSpaceProvider;

  static const _maxExtractedBytes = 400 * 1024 * 1024;

  /// 下载压缩包 + 解压 + 安全余量：约 400MB。
  static const _minimumDownloadFreeBytes = 400 * 1024 * 1024;

  Future<Directory> _support() async =>
      _supportDirectory?.call() ?? getApplicationSupportDirectory();

  Future<Directory> modelDirectory() async {
    final support = await _support();
    return Directory(p.join(support.path, 'tts', 'models', spec.id));
  }

  Future<Directory> _tempDirectory() async {
    final support = await _support();
    return Directory(p.join(support.path, 'tts', 'tmp'));
  }

  Future<File> _partialFile() async {
    final tempDir = await _tempDirectory();
    return File(p.join(tempDir.path, '${spec.id}.download.part'));
  }

  /// 尚未完成的下载字节数（用于「继续下载」文案与断点续传）。
  Future<int> partialDownloadBytes() async {
    final file = await _partialFile();
    return await file.exists() ? file.length() : 0;
  }

  Future<int?> _freeSpace(Directory directory) async {
    final provider = _freeSpaceProvider;
    if (provider != null) return provider(directory);
    if (!(Platform.isAndroid || Platform.isLinux || Platform.isMacOS)) {
      return null;
    }
    try {
      final result = await Process.run('df', ['-Pk', directory.path]);
      if (result.exitCode != 0) return null;
      final output = '${result.stdout}';
      final matches = RegExp(
        r'^\S+\s+\d+\s+\d+\s+(\d+)\s+\d+%',
        multiLine: true,
      ).allMatches(output).toList(growable: false);
      if (matches.isEmpty) return null;
      return int.parse(matches.last.group(1)!) * 1024;
    } catch (_) {
      // 有意降级：df 不可用/输出异常时不做空间预检，仍由下载/解压失败报错兜底。
      return null;
    }
  }

  Future<SherpaModelStatus> status() async {
    final dir = await modelDirectory();
    final installed = await _isComplete(dir);
    return SherpaModelStatus(installed: installed, directory: dir.path);
  }

  Future<bool> _isComplete(Directory dir) async {
    if (!await dir.exists()) return false;
    final requiredFiles = [
      spec.modelFile,
      spec.voicesFile,
      spec.tokensFile,
      ...spec.lexiconFiles,
    ];
    for (final name in requiredFiles) {
      final file = File(p.join(dir.path, name));
      if (!await file.exists() || await file.length() == 0) return false;
    }
    final dataDir = Directory(p.join(dir.path, spec.espeakDataDirectory));
    return dataDir.exists();
  }

  Uri? _mirrorUri(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const TtsException('镜像地址必须是完整的 https 链接');
    }
    return uri;
  }

  /// 下载官方模型：显式镜像 → 内置镜像 → 官方源；每个候选都必须返回
  /// 字节一致的官方包（大小与 SHA-256 校验）。
  ///
  /// 只有用户触发调用；不会在 App 启动、切换页面或选引擎时自动执行。
  Future<void> download({
    String? mirrorUrl,
    void Function(int received, int total)? onProgress,
    TtsDownloadCancelToken? cancelToken,
  }) async {
    final urls = <Uri>[];
    void addCandidate(Uri? uri) {
      if (uri != null && !urls.contains(uri)) urls.add(uri);
    }

    addCandidate(_mirrorUri(mirrorUrl));
    for (final mirror in spec.mirrorUrls) {
      addCandidate(_mirrorUri(mirror));
    }
    addCandidate(Uri.parse(spec.downloadUrl));
    final tempDir = await _tempDirectory();
    await tempDir.create(recursive: true);
    final free = await _freeSpace(tempDir);
    if (free != null && free < _minimumDownloadFreeBytes) {
      final mb = (free / (1024 * 1024)).round();
      throw TtsException('设备可用空间不足：下载并解压约需 400MB，当前仅约 ${mb}MB');
    }
    final partFile = await _partialFile();
    // 上次已下完但安装阶段失败/被系统中断：完整且校验通过的 .part 直接安装，
    // 不再重新下载 147MB。
    if (await partFile.exists() && await partFile.length() == spec.sizeBytes) {
      final digest = await _sha256File(partFile);
      if (digest == spec.sha256) {
        await _installArchive(partFile);
        await _deleteIfExists(partFile);
        return;
      }
      await _deleteIfExists(partFile);
    }
    Object? lastError;
    for (final uri in urls) {
      if (cancelToken?.isCancelled == true) throw const TtsDownloadCancelled();
      try {
        await _downloadOne(uri, partFile, onProgress, cancelToken);
        if (cancelToken?.isCancelled == true) {
          throw const TtsDownloadCancelled();
        }
        await _installArchive(partFile);
        await _deleteIfExists(partFile);
        return;
      } on TtsDownloadCancelled {
        // 用户主动取消：保留 .part，下次继续下载可断点续传。
        rethrow;
      } catch (e) {
        lastError = e;
        // 大小/SHA 不符说明这份数据不可信，删除后再换下一条线路；
        // 网络中断则保留部分文件，供下一次续传。
        if (e is TtsException &&
            (e.message.contains('大小不符') ||
                e.message.contains('SHA-256') ||
                e.message.contains('断点'))) {
          await _deleteIfExists(partFile);
        }
      }
    }
    if (lastError is TtsException) throw lastError;
    throw TtsException('模型下载失败：${lastError ?? "未知错误"}');
  }

  Future<void> _downloadOne(
    Uri uri,
    File target,
    void Function(int received, int total)? onProgress,
    TtsDownloadCancelToken? cancelToken,
  ) async {
    final client = _client ?? http.Client();
    final ownClient = _client == null;
    try {
      var existing = await target.exists() ? await target.length() : 0;
      if (existing >= spec.sizeBytes) {
        // 上一轮已下完但安装失败：重新下载，避免对已完成文件发非法 Range。
        await target.delete();
        existing = 0;
      }
      final offset = existing;
      final request = http.Request('GET', uri);
      if (offset > 0) request.headers['range'] = 'bytes=$offset-';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 60));
      final int start;
      if (response.statusCode == 206) {
        final contentRange = response.headers['content-range'] ?? '';
        final match = RegExp(r'bytes\s+(\d+)-(\d+)/(\d+)')
            .firstMatch(contentRange);
        if (match == null ||
            int.parse(match.group(1)!) != offset ||
            int.parse(match.group(3)!) != spec.sizeBytes) {
          await response.stream.drain<void>();
          throw const TtsException('服务器返回的断点范围不正确');
        }
        start = offset;
      } else if (response.statusCode == 200) {
        // 服务端不支持 Range 时退回从头下载。
        start = 0;
      } else {
        await response.stream.drain<void>();
        throw TtsException('模型下载失败：HTTP ${response.statusCode}');
      }
      final sink = target.openWrite(
        mode: start > 0 ? FileMode.append : FileMode.write,
      );
      var received = start;
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 60),
        )) {
          if (cancelToken?.isCancelled == true) {
            throw const TtsDownloadCancelled();
          }
          received += chunk.length;
          if (received > spec.sizeBytes) {
            throw TtsException('模型文件大小不符（收到超过 ${spec.sizeBytes} 字节）');
          }
          sink.add(chunk);
          onProgress?.call(received, spec.sizeBytes);
        }
        await sink.flush();
        await sink.close();
      } catch (_) {
        await sink.close();
        rethrow;
      }
      if (cancelToken?.isCancelled == true) throw const TtsDownloadCancelled();
      if (received != spec.sizeBytes) {
        throw TtsException(
          '模型下载中断（已收到 $received / ${spec.sizeBytes} 字节），可继续下载',
        );
      }
      final digest = await _sha256File(target);
      if (digest != spec.sha256) {
        throw const TtsException('模型文件 SHA-256 校验失败，已拒绝安装');
      }
    } catch (e) {
      if (e is TtsException) rethrow;
      throw TtsException('模型下载失败：$e');
    } finally {
      if (ownClient) client.close();
    }
  }

  /// 导入用户已经从浏览器/电脑下载好的官方模型包（.tar.bz2）。
  ///
  /// 必须先通过同一份 SHA-256 校验；只接受官方字节，不支持任意 ONNX 模型。
  Future<void> importArchive(File archive) async {
    if (!await archive.exists()) {
      throw const TtsException('找不到要导入的模型包');
    }
    final length = await archive.length();
    if (length != spec.sizeBytes) {
      throw TtsException('模型包大小不符（$length 字节，应为 ${spec.sizeBytes}）');
    }
    final digest = await _sha256File(archive);
    if (digest != spec.sha256) {
      throw const TtsException('模型包 SHA-256 校验失败，已拒绝导入');
    }
    await _installArchive(archive);
    await _deleteIfExists(await _partialFile());
  }

  Future<void> _installArchive(File archive) async {
    final tempDir = await _tempDirectory();
    await _cleanStaleExtractDirs(tempDir);
    final target = await modelDirectory();
    final parent = target.parent;
    if (await parent.exists()) {
      // 先修复上一次被系统中断的替换现场，再开始本次解压。
      await _recoverInterruptedInstall(parent, target);
    }
    final extractRoot = Directory(
      p.join(tempDir.path, 'extract_${DateTime.now().microsecondsSinceEpoch}'),
    );
    await extractRoot.create(recursive: true);
    try {
      await _extractArchiveInIsolate(
        archive.path,
        extractRoot.path,
        _maxExtractedBytes,
      );
      final extracted = Directory(p.join(extractRoot.path, spec.topDirectory));
      if (!await _isComplete(extracted)) {
        throw const TtsException('模型包内容不完整，缺少模型文件或词典');
      }
      await parent.create(recursive: true);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final staging = Directory(
        p.join(parent.path, '.${spec.id}.staging_$stamp'),
      );
      final backup = Directory(
        p.join(parent.path, '.${spec.id}.backup_$stamp'),
      );
      try {
        // 先在目标同目录组装完整副本并校验；旧模型在整个过程中保持不动。
        try {
          await extracted.rename(staging.path);
        } on FileSystemException {
          await _copyDirectory(extracted, staging);
        }
        if (!await _isComplete(staging)) {
          throw const TtsException('模型包内容不完整，缺少模型文件或词典');
        }
        final hadTarget = await target.exists();
        if (hadTarget) {
          await target.rename(backup.path);
        }
        try {
          await staging.rename(target.path);
        } catch (e) {
          // 新目录替换失败时把旧模型换回来。
          if (hadTarget && await backup.exists() && !await target.exists()) {
            await backup.rename(target.path);
          }
          rethrow;
        }
        if (hadTarget) {
          await _deleteQuietly(backup, recursive: true);
        }
      } catch (e) {
        await _deleteQuietly(staging, recursive: true);
        if (e is TtsException) rethrow;
        throw TtsException('模型安装失败，已保留原模型：$e');
      }
    } finally {
      await _deleteQuietly(extractRoot, recursive: true);
    }
  }

  /// 处理上次安装被系统杀掉留下的现场：
  /// - 目标不存在但存在 backup：把最近的 backup 换回目标；
  /// - 目标已存在：删除遗留 backup（新模型已就位）；
  /// - staging 一律删除（未完成/未替换的副本）。
  Future<void> _recoverInterruptedInstall(
    Directory parent,
    Directory target,
  ) async {
    final stagingPrefix = '.${spec.id}.staging_';
    final backupPrefix = '.${spec.id}.backup_';
    final entries = await parent.list(followLinks: false).toList();
    final backups =
        entries
            .whereType<Directory>()
            .where((d) => p.basename(d.path).startsWith(backupPrefix))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    if (!await target.exists() && backups.isNotEmpty) {
      final restore = backups.removeLast();
      try {
        await restore.rename(target.path);
      } catch (_) {
        // 换回失败时保留 backup，下一次安装继续尝试。
      }
    }
    if (await target.exists()) {
      for (final backup in backups) {
        await _deleteQuietly(backup, recursive: true);
      }
    }
    for (final entry in entries.whereType<Directory>()) {
      if (p.basename(entry.path).startsWith(stagingPrefix)) {
        await _deleteQuietly(entry, recursive: true);
      }
    }
  }

  /// 清理上次进程被杀/闪退留下的解压目录（保留 .download.part 供续传）。
  Future<void> _cleanStaleExtractDirs(Directory tempDir) async {
    if (!await tempDir.exists()) return;
    await for (final entity in tempDir.list(followLinks: false)) {
      if (entity is Directory &&
          p.basename(entity.path).startsWith('extract_')) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // 清理失败不阻断安装；本次成功后会继续清理当前解压目录。
        }
      }
    }
  }

  Future<void> deleteModel() async {
    final dir = await modelDirectory();
    final parent = dir.parent;
    await _deleteIfExists(dir, recursive: true);
    if (await parent.exists()) {
      await for (final entity in parent.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = p.basename(entity.path);
        if (name.startsWith('.${spec.id}.backup_') ||
            name.startsWith('.${spec.id}.staging_')) {
          await _deleteQuietly(entity, recursive: true);
        }
      }
    }
    final tempDir = await _tempDirectory();
    await _deleteIfExists(tempDir, recursive: true);
  }

  Future<String> _sha256File(File file) async {
    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    await for (final chunk in file.openRead()) {
      hashSink.add(chunk);
    }
    hashSink.close();
    return digestSink.value.toString();
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = p.basename(entity.path);
      final dest = p.join(target.path, name);
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(dest));
      } else if (entity is File) {
        await entity.copy(dest);
      }
    }
  }

  Future<void> _deleteIfExists(
    FileSystemEntity entity, {
    bool recursive = false,
  }) async {
    if (await entity.exists()) {
      await entity.delete(recursive: recursive);
    }
  }

  /// 清理失败不能掩盖原始错误，也不能把已安装成功的新模型判为失败。
  Future<void> _deleteQuietly(
    FileSystemEntity entity, {
    bool recursive = false,
  }) async {
    try {
      await _deleteIfExists(entity, recursive: recursive);
    } catch (_) {
      // 下次安装会再次清理。
    }
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
