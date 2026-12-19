// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tts_models.dart';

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
  }) : _client = client,
       _supportDirectory = supportDirectory;

  final SherpaModelSpec spec;
  final http.Client? _client;
  final Future<Directory> Function()? _supportDirectory;

  static const _maxExtractedBytes = 400 * 1024 * 1024;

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
    final tempFile = File(p.join(tempDir.path, '${spec.id}.download.tar.bz2'));
    Object? lastError;
    for (final uri in urls) {
      try {
        await _downloadOne(uri, tempFile, onProgress);
        await _installArchive(tempFile);
        await _deleteIfExists(tempFile);
        return;
      } catch (e) {
        lastError = e;
        await _deleteIfExists(tempFile);
      }
    }
    if (lastError is TtsException) throw lastError;
    throw TtsException('模型下载失败：${lastError ?? "未知错误"}');
  }

  Future<void> _downloadOne(
    Uri uri,
    File target,
    void Function(int received, int total)? onProgress,
  ) async {
    final client = _client ?? http.Client();
    final ownClient = _client == null;
    try {
      final request = http.Request('GET', uri);
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw TtsException('模型下载失败：HTTP ${response.statusCode}');
      }
      final total = response.contentLength ?? spec.sizeBytes;
      final sink = target.openWrite();
      var received = 0;
      final digestSink = _DigestSink();
      final hashSink = sha256.startChunkedConversion(digestSink);
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 60),
        )) {
          received += chunk.length;
          sink.add(chunk);
          hashSink.add(chunk);
          onProgress?.call(received, total);
        }
        await sink.flush();
        await sink.close();
        hashSink.close();
      } catch (_) {
        await sink.close();
        rethrow;
      }
      if (received != spec.sizeBytes) {
        throw TtsException('模型文件大小不符（收到 $received 字节，应为 ${spec.sizeBytes}）');
      }
      final digest = digestSink.value?.toString();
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
  }

  Future<void> _installArchive(File archive) async {
    final tempDir = await _tempDirectory();
    final extractRoot = Directory(
      p.join(tempDir.path, 'extract_${DateTime.now().microsecondsSinceEpoch}'),
    );
    await extractRoot.create(recursive: true);
    try {
      await extractFileToDisk(
        archive.path,
        extractRoot.path,
        verify: true,
        maxSize: _maxExtractedBytes,
      );
      final extracted = Directory(p.join(extractRoot.path, spec.topDirectory));
      if (!await _isComplete(extracted)) {
        throw const TtsException('模型包内容不完整，缺少模型文件或词典');
      }
      final target = await modelDirectory();
      await target.parent.create(recursive: true);
      if (await target.exists()) await target.delete(recursive: true);
      try {
        await extracted.rename(target.path);
      } on FileSystemException {
        await _copyDirectory(extracted, target);
      }
    } finally {
      await _deleteIfExists(extractRoot, recursive: true);
    }
  }

  Future<void> deleteModel() async {
    final dir = await modelDirectory();
    await _deleteIfExists(dir, recursive: true);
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
