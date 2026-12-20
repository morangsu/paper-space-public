import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:paper_space/features/tts/sherpa_model_manager.dart';
import 'package:paper_space/features/tts/tts_models.dart';

Uint8List _buildArchive({bool complete = true}) {
  final archive = Archive();
  void add(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile('test-model/$path', bytes.length, bytes));
  }

  add('model.int8.onnx', 'fake model');
  add('voices.bin', 'fake voices');
  add('tokens.txt', 'fake tokens');
  if (complete) {
    add('lexicon-us-en.txt', 'fake en lexicon');
    add('lexicon-zh.txt', 'fake zh lexicon');
  }
  add('espeak-ng-data/phontab', 'fake data');
  return Uint8List.fromList(
    BZip2Encoder().encode(TarEncoder().encode(archive)),
  );
}

SherpaModelSpec _spec(
  Uint8List bytes, {
  String? digest,
  List<String> mirrorUrls = const [],
}) => SherpaModelSpec(
  id: 'test-model',
  archiveName: 'test-model.tar.bz2',
  downloadUrl: 'https://example.com/test-model.tar.bz2',
  sha256: digest ?? sha256.convert(bytes).toString(),
  sizeBytes: bytes.length,
  topDirectory: 'test-model',
  modelFile: 'model.int8.onnx',
  voicesFile: 'voices.bin',
  tokensFile: 'tokens.txt',
  lexiconFiles: const ['lexicon-us-en.txt', 'lexicon-zh.txt'],
  espeakDataDirectory: 'espeak-ng-data',
  mirrorUrls: mirrorUrls,
);

void main() {
  late Directory tmp;
  late Uint8List archiveBytes;
  late File archiveFile;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('sherpa_model_test');
    archiveBytes = _buildArchive();
    archiveFile = File(p.join(tmp.path, 'test-model.tar.bz2'));
    await archiveFile.writeAsBytes(archiveBytes, flush: true);
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<Directory> support() async {
    final dir = Directory(p.join(tmp.path, 'support'));
    await dir.create(recursive: true);
    return dir;
  }

  test('官方 Kokoro 模型清单固定为 int8 中文+英文包', () {
    expect(kKokoroInt8ModelSpec.id, 'kokoro-int8-multi-lang-v1_1');
    expect(kKokoroInt8ModelSpec.sizeBytes, 147052523);
    expect(
      kKokoroInt8ModelSpec.sha256,
      '259c9c8bc906d6078e4e0570421885dabb68b539c2f970fcbb890a58eeaf3e9c',
    );
    expect(kKokoroInt8ModelSpec.lexiconFiles, contains('lexicon-zh.txt'));
    expect(kKokoroInt8ModelSpec.mirrorUrls, isNotEmpty);
    expect(
      kKokoroInt8ModelSpec.mirrorUrls.every(
        (url) => Uri.parse(url).scheme == 'https',
      ),
      isTrue,
    );
  });

  test('导入官方字节：校验后解压到应用支持目录并可删除', () async {
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      supportDirectory: support,
    );
    expect((await manager.status()).installed, isFalse);
    await manager.importArchive(archiveFile);
    final status = await manager.status();
    expect(status.installed, isTrue);
    expect(
      await File(p.join(status.directory, 'model.int8.onnx')).exists(),
      isTrue,
    );
    expect(
      await Directory(p.join(status.directory, 'espeak-ng-data')).exists(),
      isTrue,
    );
    await manager.deleteModel();
    expect((await manager.status()).installed, isFalse);
  });

  test('导入 SHA-256 不匹配的包被拒绝，不落盘', () async {
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes, digest: '0' * 64),
      supportDirectory: support,
    );
    await expectLater(
      manager.importArchive(archiveFile),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('SHA-256'),
        ),
      ),
    );
    expect((await manager.status()).installed, isFalse);
  });

  test('新包内容不完整时保留已安装的旧模型', () async {
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      supportDirectory: support,
    );
    await manager.importArchive(archiveFile);
    final status = await manager.status();
    final model = File(p.join(status.directory, 'model.int8.onnx'));
    await model.writeAsString('old model');

    final incompleteBytes = _buildArchive(complete: false);
    final incompleteFile = File(p.join(tmp.path, 'incomplete.tar.bz2'));
    await incompleteFile.writeAsBytes(incompleteBytes, flush: true);
    final badManager = SherpaModelManager(
      spec: _spec(incompleteBytes),
      supportDirectory: support,
    );
    await expectLater(
      badManager.importArchive(incompleteFile),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('不完整'),
        ),
      ),
    );
    expect(await model.readAsString(), 'old model');
    expect((await manager.status()).installed, isTrue);
  });

  test('安装中断留下 backup/staging 时，下次安装先恢复旧模型', () async {
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      supportDirectory: support,
    );
    await manager.importArchive(archiveFile);
    final status = await manager.status();
    final target = Directory(status.directory);
    final parent = target.parent;
    final model = File(p.join(target.path, 'model.int8.onnx'));
    await model.writeAsString('old model');

    // 模拟“旧模型已改名为 backup，新 staging 尚未替换”时进程被杀。
    final backup = Directory(p.join(parent.path, '.test-model.backup_000001'));
    final staging = Directory(
      p.join(parent.path, '.test-model.staging_000002'),
    );
    await target.rename(backup.path);
    await staging.create(recursive: true);
    await File(p.join(staging.path, 'partial')).writeAsString('junk');

    final incompleteBytes = _buildArchive(complete: false);
    final incompleteFile = File(p.join(tmp.path, 'incomplete2.tar.bz2'));
    await incompleteFile.writeAsBytes(incompleteBytes, flush: true);
    final badManager = SherpaModelManager(
      spec: _spec(incompleteBytes),
      supportDirectory: support,
    );
    await expectLater(
      badManager.importArchive(incompleteFile),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('不完整'),
        ),
      ),
    );

    expect((await manager.status()).installed, isTrue);
    expect(await model.readAsString(), 'old model');
    final leftovers = await parent
        .list(followLinks: false)
        .map((e) => p.basename(e.path))
        .where(
          (name) =>
              name.startsWith('.test-model.backup_') ||
              name.startsWith('.test-model.staging_'),
        )
        .toList();
    expect(leftovers, isEmpty);
  });

  test('下载走流式 HTTP，校验成功后安装', () async {
    final progress = <double>[];
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://example.com/test-model.tar.bz2');
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: support,
    );
    await manager.download(
      onProgress: (received, total) => progress.add(received / total),
    );
    expect((await manager.status()).installed, isTrue);
    expect(progress, isNotEmpty);
    expect(progress.last, 1.0);
  });

  test('断点续传：已有部分文件时发送 Range 并下载剩余字节', () async {
    final supportDir = await support();
    final tempDir = Directory(p.join(supportDir.path, 'tts', 'tmp'));
    await tempDir.create(recursive: true);
    final split = archiveBytes.length ~/ 2;
    final part = File(p.join(tempDir.path, 'test-model.download.part'));
    await part.writeAsBytes(archiveBytes.sublist(0, split), flush: true);
    String? range;
    final client = MockClient((request) async {
      range = request.headers['range'];
      return http.Response.bytes(
        archiveBytes.sublist(split),
        206,
        headers: {
          'content-range':
              'bytes $split-${archiveBytes.length - 1}/${archiveBytes.length}',
        },
      );
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: () async => supportDir,
    );
    await manager.download();
    expect(range, 'bytes=$split-');
    expect((await manager.status()).installed, isTrue);
    expect(await manager.partialDownloadBytes(), 0);
  });

  test('完整且校验通过的部分文件直接安装，不再重新下载', () async {
    final supportDir = await support();
    final tempDir = Directory(p.join(supportDir.path, 'tts', 'tmp'));
    await tempDir.create(recursive: true);
    final part = File(p.join(tempDir.path, 'test-model.download.part'));
    await part.writeAsBytes(archiveBytes, flush: true);
    var requested = false;
    final client = MockClient((request) async {
      requested = true;
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: () async => supportDir,
    );
    await manager.download();
    expect(requested, isFalse);
    expect((await manager.status()).installed, isTrue);
    expect(await manager.partialDownloadBytes(), 0);
  });

  test('完整但校验失败的部分文件会被删除并重新下载', () async {
    final supportDir = await support();
    final tempDir = Directory(p.join(supportDir.path, 'tts', 'tmp'));
    await tempDir.create(recursive: true);
    final corrupt = Uint8List.fromList(archiveBytes);
    corrupt[0] ^= 0xFF;
    final part = File(p.join(tempDir.path, 'test-model.download.part'));
    await part.writeAsBytes(corrupt, flush: true);
    var requested = false;
    final client = MockClient((request) async {
      requested = true;
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: () async => supportDir,
    );
    await manager.download();
    expect(requested, isTrue);
    expect((await manager.status()).installed, isTrue);
    expect(await manager.partialDownloadBytes(), 0);
  });

  test('取消下载会停止并将部分文件保留给续传', () async {
    final supportDir = await support();
    final split = archiveBytes.length ~/ 2;
    final client = MockClient.streaming((request, body) async {
      final stream = Stream<List<int>>.fromIterable([
        archiveBytes.sublist(0, split),
        archiveBytes.sublist(split),
      ]);
      return http.StreamedResponse(
        stream,
        200,
        contentLength: archiveBytes.length,
      );
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: () async => supportDir,
    );
    final token = TtsDownloadCancelToken();
    await expectLater(
      manager.download(
        cancelToken: token,
        onProgress: (received, total) {
          if (received >= split) token.cancel();
        },
      ),
      throwsA(isA<TtsDownloadCancelled>()),
    );
    expect(await manager.partialDownloadBytes(), split);
    expect((await manager.status()).installed, isFalse);
  });

  test('可用空间不足时不发起下载', () async {
    var requested = false;
    final client = MockClient((request) async {
      requested = true;
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: support,
      freeSpaceProvider: (_) async => 1024,
    );
    await expectLater(
      manager.download(),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('可用空间不足'),
        ),
      ),
    );
    expect(requested, isFalse);
  });

  test('镜像失败时回退官方源，镜像必须 https', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.toString());
      if (requests.length == 1) return http.Response('bad gateway', 502);
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(archiveBytes),
      client: client,
      supportDirectory: support,
    );
    await expectLater(
      manager.download(mirrorUrl: 'http://mirror.example/test-model.tar.bz2'),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('https'),
        ),
      ),
    );
    await manager.download(
      mirrorUrl: 'https://mirror.example/test-model.tar.bz2',
    );
    expect(requests, [
      'https://mirror.example/test-model.tar.bz2',
      'https://example.com/test-model.tar.bz2',
    ]);
    expect((await manager.status()).installed, isTrue);
  });

  test('内置镜像按优先级优先，第一个成功时不访问官方源', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.toString());
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(
        archiveBytes,
        mirrorUrls: const [
          'https://mirror1.example/test-model.tar.bz2',
          'https://mirror2.example/test-model.tar.bz2',
        ],
      ),
      client: client,
      supportDirectory: support,
    );
    await manager.download();
    expect(requests, ['https://mirror1.example/test-model.tar.bz2']);
    expect((await manager.status()).installed, isTrue);
  });

  test('内置镜像全部失败后才回退官方源', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.toString());
      if (requests.length <= 2) return http.Response('bad gateway', 502);
      return http.Response.bytes(archiveBytes, 200);
    });
    final manager = SherpaModelManager(
      spec: _spec(
        archiveBytes,
        mirrorUrls: const [
          'https://mirror1.example/test-model.tar.bz2',
          'https://mirror2.example/test-model.tar.bz2',
        ],
      ),
      client: client,
      supportDirectory: support,
    );
    await manager.download();
    expect(requests, [
      'https://mirror1.example/test-model.tar.bz2',
      'https://mirror2.example/test-model.tar.bz2',
      'https://example.com/test-model.tar.bz2',
    ]);
    expect((await manager.status()).installed, isTrue);
  });
}
