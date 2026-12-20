import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/host_sync_models.dart';
import 'package:paper_space/features/sync/host_sync_provider.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_provider.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_medium.dart';
import 'package:paper_space/features/sync/sync_settings.dart';

String _samplePackage({
  String deviceId = 'dev-peer',
  String deviceName = '手机',
  DateTime? exportedAt,
}) {
  return encodeSyncEnvelope(
    SyncEnvelope(
      deviceId: deviceId,
      deviceName: deviceName,
      exportedAt: exportedAt ?? DateTime.utc(2026, 12, 16, 8),
      rowCounts: const {'cards': 3},
      schemaVersion: 8,
      iterations: 1000,
      salt: 'c2FsdA==',
      nonce: 'bm9uY2U=',
      mac: 'bWFj',
      payload: 'cGF5bG9hZA==',
    ),
  );
}

/// 本地假 GitHub/Gitee contents API。file 以仓库相对路径为 key，记录写入历史。
class FakeHost {
  FakeHost({required this.requiredToken, required this.host});

  final String requiredToken;
  final String host;
  final Map<String, String> files = {};
  final Map<String, String> shas = {};
  final List<Map<String, dynamic>> writes = [];
  final List<String> deletes = [];
  final List<Uri> requests = [];
  int conflictOnceOnPut = 0;
  late HttpServer _server;

  Uri get base => Uri.parse('http://127.0.0.1:${_server.port}/api');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> stop() => _server.close(force: true);

  void _json(HttpResponse response, int status, Object body) {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    response.close();
  }

  Future<void> _handle(HttpRequest request) async {
    requests.add(request.uri);
    final auth = request.headers.value('authorization') ?? '';
    if (auth != 'Bearer $requiredToken') {
      _json(request.response, 401, {'message': 'bad credentials'});
      return;
    }
    final segments = request.uri.pathSegments;
    // /api/repos/{owner}/{repo}/contents[/path...]
    final idx = segments.indexOf('contents');
    if (idx < 0) {
      if (request.method == 'GET' && segments.contains('repos')) {
        _json(request.response, 200, {'full_name': 'me/cards'});
      } else {
        _json(request.response, 404, {'message': 'not found'});
      }
      return;
    }
    final path = segments.skip(idx + 1).join('/');
    final method = request.method;
    final accept = request.headers.value('accept') ?? '';
    if (method == 'GET') {
      if (files.containsKey(path)) {
        if (accept.contains('raw')) {
          request.response.statusCode = 200;
          request.response.write(files[path]);
          await request.response.close();
          return;
        }
        _json(request.response, 200, {
          'type': 'file',
          'name': path.split('/').last,
          'path': path,
          'sha': shas[path],
          'content': base64Encode(utf8.encode(files[path]!)),
          'download_url': '${base.toString()}/download/$path',
        });
        return;
      }
      // 目录列表
      final prefix = path.isEmpty ? '' : '$path/';
      final rows = <Map<String, dynamic>>[];
      for (final entry in files.entries) {
        if (!entry.key.startsWith(prefix)) continue;
        final rest = entry.key.substring(prefix.length);
        if (rest.contains('/')) continue;
        rows.add({
          'type': 'file',
          'name': rest,
          'path': entry.key,
          'sha': shas[entry.key],
        });
      }
      if (rows.isEmpty && path.isNotEmpty) {
        _json(request.response, 404, {'message': 'not found'});
      } else {
        _json(request.response, 200, rows);
      }
      return;
    }
    if (method == 'PUT' || method == 'POST') {
      final body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      if (host == syncHostGitee &&
          method == 'POST' &&
          files.containsKey(path)) {
        _json(request.response, 422, {'message': 'already exists'});
        return;
      }
      if (method == 'PUT' && body['sha'] != null && !files.containsKey(path)) {
        _json(request.response, 404, {'message': 'not found'});
        return;
      }
      if (method == 'PUT' && body['sha'] != null && body['sha'] != shas[path]) {
        _json(request.response, 409, {'message': 'sha mismatch'});
        return;
      }
      if (conflictOnceOnPut > 0 && method == 'PUT') {
        conflictOnceOnPut--;
        // 模拟另一台设备抢先更新，旧 sha 失效。
        shas[path] = 'remote-new-sha';
        _json(request.response, 409, {'message': 'sha mismatch'});
        return;
      }
      writes.add({'method': method, 'path': path, 'body': body});
      files[path] = utf8.decode(base64Decode(body['content'] as String));
      shas[path] = 'sha-${writes.length}';
      _json(request.response, method == 'POST' ? 201 : 200, {
        'content': {'path': path, 'sha': shas[path]},
      });
      return;
    }
    if (method == 'DELETE') {
      Map<String, dynamic>? body;
      if (request.headers.contentLength > 0) {
        body = jsonDecode(
          await utf8.decoder.bind(request).join(),
        ) as Map<String, dynamic>;
      }
      final sha =
          (body?['sha'] as String?) ?? request.uri.queryParameters['sha'];
      if (!files.containsKey(path)) {
        _json(request.response, 404, {'message': 'not found'});
        return;
      }
      if (sha != null && sha != shas[path]) {
        _json(request.response, 409, {'message': 'sha mismatch'});
        return;
      }
      files.remove(path);
      shas.remove(path);
      deletes.add(path);
      _json(request.response, 200, {'content': null});
      return;
    }
    _json(request.response, 405, {'message': 'method not allowed'});
  }
}

void main() {
  group('GitHub/Gitee HostSyncProvider', () {
    late FakeHost github;
    late FakeHost gitee;

    setUp(() async {
      github = FakeHost(requiredToken: 'gh-token', host: syncHostGithub);
      gitee = FakeHost(requiredToken: 'gitee-token', host: syncHostGitee);
      await github.start();
      await gitee.start();
    });
    tearDown(() async {
      await github.stop();
      await gitee.stop();
    });

    HostSyncProvider githubProvider({String directory = ''}) =>
        HostSyncProvider(
          config: HostSyncConfig(
            host: syncHostGithub,
            repo: 'me/cards',
            branch: 'main',
            directory: directory,
            token: 'gh-token',
            apiBase: github.base.toString(),
          ),
        );

    HostSyncProvider giteeProvider() => HostSyncProvider(
      config: HostSyncConfig(
        host: syncHostGitee,
        repo: 'me/cards',
        branch: 'master',
        directory: 'sync',
        token: 'gitee-token',
        apiBase: '${gitee.base}/v5',
      ),
    );

    test('GitHub 新建文件用 PUT，内容 base64 写入，无 sha', () async {
      final provider = githubProvider(directory: 'sync');
      await provider.writeLocal('dev-1', _samplePackage());
      expect(github.writes, hasLength(1));
      final write = github.writes.single;
      expect(write['method'], 'PUT');
      expect(write['path'], 'sync/paper_space.dev-1.sync.json');
      expect((write['body'] as Map)['sha'], isNull);
      expect((write['body'] as Map)['branch'], 'main');
      expect(
        (write['body'] as Map)['content'],
        base64Encode(utf8.encode(_samplePackage())),
      );
    });

    test('GitHub 更新已存在文件会带上旧 blob SHA', () async {
      final provider = githubProvider();
      await provider.writeLocal('dev-1', _samplePackage());
      final oldSha = github.shas['paper_space.dev-1.sync.json'];
      final newer = _samplePackage(exportedAt: DateTime.utc(2026, 12, 16, 9));
      await provider.writeLocal('dev-1', newer);
      expect(github.writes, hasLength(2));
      final second = github.writes.last;
      expect((second['body'] as Map)['sha'], oldSha);
      expect(github.files['paper_space.dev-1.sync.json'], newer);
    });

    test('GitHub 写入遇 409 会重读 SHA 再重试一次', () async {
      final provider = githubProvider();
      await provider.writeLocal('dev-1', _samplePackage());
      github.conflictOnceOnPut = 1;
      final newer = _samplePackage(exportedAt: DateTime.utc(2026, 12, 16, 10));
      await provider.writeLocal('dev-1', newer);
      expect(github.files['paper_space.dev-1.sync.json'], newer);
      expect(github.writes.length, 2);
      final retry = github.writes.last;
      expect((retry['body'] as Map)['sha'], 'remote-new-sha');
    });

    test('GitHub 列目录 + raw 读取所有对端包，忽略无关文件', () async {
      final provider = githubProvider(directory: 'sync');
      await provider.writeLocal('dev-1', _samplePackage(deviceId: 'dev-1'));
      await provider.writeLocal(
        'dev-2',
        _samplePackage(
          deviceId: 'dev-2',
          exportedAt: DateTime.utc(2026, 12, 16, 9),
        ),
      );
      // 干扰文件
      github.files['sync/notes.txt'] = 'hello';
      github.shas['sync/notes.txt'] = 'x';
      final all = await provider.readAll();
      expect(all.map((p) => p.info.deviceId).toList(), ['dev-2', 'dev-1']);
    });

    test('Gitee 新建用 POST、更新用 PUT，Token 只走 Authorization 头', () async {
      final provider = giteeProvider();
      await provider.writeLocal('dev-1', _samplePackage());
      expect(gitee.writes.single['method'], 'POST');
      expect(gitee.writes.single['path'], 'sync/paper_space.dev-1.sync.json');
      expect(
        (gitee.writes.single['body'] as Map).containsKey('access_token'),
        isFalse,
      );
      await provider.writeLocal(
        'dev-1',
        _samplePackage(exportedAt: DateTime.utc(2026, 12, 16, 9)),
      );
      expect(gitee.writes.last['method'], 'PUT');
      expect((gitee.writes.last['body'] as Map)['sha'], 'sha-1');
      expect(
        gitee.requests.every(
          (uri) => !uri.queryParameters.containsKey('access_token'),
        ),
        isTrue,
        reason: 'Token 不应出现在 URL 查询参数中',
      );
    });

    test('Gitee 读取 contents 响应中的 base64 content', () async {
      final provider = giteeProvider();
      await provider.writeLocal('dev-1', _samplePackage());
      final all = await provider.readAll();
      expect(all.single.info.deviceId, 'dev-peer');
    });

    test('错误 Token → SyncAuthException', () async {
      final provider = HostSyncProvider(
        config: HostSyncConfig(
          host: syncHostGithub,
          repo: 'me/cards',
          token: 'wrong',
          apiBase: github.base.toString(),
        ),
      );
      await expectLater(provider.readAll(), throwsA(isA<SyncAuthException>()));
    });

    test('isReady 在目录不存在但仓库可达时为 true', () async {
      final provider = githubProvider(directory: 'new-dir');
      expect(await provider.isReady(), isTrue);
    });

    test('GitHub/Gitee 按设备 ID 删除旧包（更新后删除不存在的包视为成功）', () async {
      final gh = githubProvider(directory: 'sync');
      await gh.writeLocal('dev-1', _samplePackage(deviceId: 'dev-1'));
      expect(github.files, contains('sync/paper_space.dev-1.sync.json'));
      await gh.deletePackage('dev-1');
      expect(github.files, isNot(contains('sync/paper_space.dev-1.sync.json')));
      expect(github.deletes, ['sync/paper_space.dev-1.sync.json']);
      await gh.deletePackage('dev-1');

      final ge = giteeProvider();
      await ge.writeLocal('dev-1', _samplePackage(deviceId: 'dev-1'));
      await ge.deletePackage('dev-1');
      expect(gitee.files, isNot(contains('sync/paper_space.dev-1.sync.json')));
      expect(gitee.deletes, ['sync/paper_space.dev-1.sync.json']);
      await expectLater(
        gh.deletePackage('../escape'),
        throwsA(isA<SyncFormatException>()),
      );
    });
  });

  group('设置与安全存储', () {
    late AppDatabase db;
    late InMemorySyncSecretStore secrets;
    late SyncSettingsRepository repo;

    setUp(() {
      db = AppDatabase.inMemory();
      secrets = InMemorySyncSecretStore();
      repo = SyncSettingsRepository(db, secrets: secrets);
    });
    tearDown(() async => db.close());

    test('保存 GitHub/Gitee 配置：Token 只进安全存储，DB 不落明文', () async {
      await repo.saveGithub(
        repo: 'me/cards',
        branch: 'main',
        directory: 'sync',
        token: 'gh-secret',
      );
      await repo.saveGitee(
        repo: 'me/cards',
        branch: 'master',
        directory: 'sync',
        token: 'gitee-secret',
      );
      expect(await secrets.readHostToken('github'), 'gh-secret');
      expect(await secrets.readHostToken('gitee'), 'gitee-secret');
      final settings = await repo.load();
      expect(settings.githubRepo, 'me/cards');
      expect(settings.githubBranch, 'main');
      expect(settings.githubDirectory, 'sync');
      expect(settings.githubToken, 'gh-secret');
      expect(settings.hasGithub, isTrue);
      expect(settings.giteeRepo, 'me/cards');
      expect(settings.giteeToken, 'gitee-secret');
      expect(settings.hasGitee, isTrue);
      final rows = await db
          .customSelect('SELECT key, value FROM app_settings')
          .get();
      final dump = rows
          .map((r) => '${r.read<String>('key')}=${r.read<String>('value')}')
          .join(';');
      expect(dump, isNot(contains('gh-secret')));
      expect(dump, isNot(contains('gitee-secret')));
    });

    test('清除 GitHub/Gitee：安全存储和设置一起清空', () async {
      await repo.saveGithub(
        repo: 'me/cards',
        branch: 'main',
        directory: '',
        token: 'gh-secret',
      );
      await repo.clearGithub();
      expect(await secrets.readHostToken('github'), isNull);
      final s = await repo.load();
      expect(s.hasGithub, isFalse);
      expect(s.githubRepo, isEmpty);
      expect(s.githubBranch, 'main');
    });

    test('providerFor 按设置返回 GitHub/Gitee 介质，默认分支可分别保存', () async {
      final g = await providerFor(
        const SyncSettings(
          deviceId: 'd1',
          deviceName: '手机',
          medium: mediumGithub,
          githubRepo: 'me/cards',
          githubToken: 't',
        ),
      );
      expect(g, isA<HostSyncProvider>());
      expect(g.id, 'github');
      final e = await providerFor(
        const SyncSettings(
          deviceId: 'd1',
          deviceName: '手机',
          medium: mediumGitee,
          giteeRepo: 'me/cards',
          giteeToken: 't',
        ),
      );
      expect(e, isA<HostSyncProvider>());
      expect(e.id, 'gitee');
      expect((e as HostSyncProvider).config.normalizedBranch, 'master');
    });
  });
}
