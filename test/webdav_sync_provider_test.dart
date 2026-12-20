import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_provider.dart';
import 'package:paper_space/features/sync/webdav_sync_provider.dart';

/// 本地假 WebDAV：够用来验证 MKCOL/PROPFIND/GET/PUT 的行为，不需要网络。
class FakeDav {
  FakeDav({this.user = 'u', this.password = 'p', this.requireAuth = true});

  final String user;
  final String password;
  final bool requireAuth;
  final Map<String, String> files = {};
  final Set<String> dirs = {'/dav/'};
  String? hrefOverride;

  late HttpServer _server;
  StreamSubscription<HttpRequest>? _sub;

  Uri get base => Uri.parse('http://127.0.0.1:${_server.port}/dav/');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _sub = _server.listen(_handle);
  }

  Future<void> stop() async {
    await _sub?.cancel();
    await _server.close(force: true);
  }

  String _token() => 'Basic ${base64Encode(utf8.encode('$user:$password'))}';

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    if (requireAuth && request.headers.value('authorization') != _token()) {
      request.response.statusCode = 401;
      await request.response.close();
      return;
    }
    switch (request.method) {
      case 'PROPFIND':
        final dirPath = path.endsWith('/') ? path : '$path/';
        if (!dirs.contains(dirPath)) {
          request.response.statusCode = 404;
          await request.response.close();
          return;
        }
        final depth = request.headers.value('depth') ?? '1';
        final body = StringBuffer(
          '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">',
        );
        body.write('<d:response><d:href>$dirPath</d:href></d:response>');
        if (depth != '0') {
          for (final file in files.keys) {
            if (file.startsWith(dirPath) &&
                !file.substring(dirPath.length).contains('/')) {
              body.write('<d:response><d:href>$file</d:href></d:response>');
              if (hrefOverride != null) {
                body.write(
                  '<d:response><d:href>$hrefOverride</d:href></d:response>',
                );
              }
            }
          }
        }
        body.write('</d:multistatus>');
        request.response.statusCode = 207;
        request.response.headers.contentType = ContentType(
          'application',
          'xml',
        );
        request.response.write(body.toString());
        await request.response.close();
      case 'MKCOL':
        dirs.add(path.endsWith('/') ? path : '$path/');
        request.response.statusCode = 201;
        await request.response.close();
      case 'PUT':
        final text = await utf8.decoder.bind(request).join();
        files[path] = text;
        request.response.statusCode = 201;
        await request.response.close();
      case 'GET':
        final text = files[path];
        if (text == null) {
          request.response.statusCode = 404;
        } else {
          request.response.statusCode = 200;
          request.response.write(text);
        }
        await request.response.close();
      case 'DELETE':
        if (files.remove(path) != null) {
          request.response.statusCode = 204;
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      default:
        request.response.statusCode = 405;
        await request.response.close();
    }
  }
}

SyncEnvelope envelope({String deviceId = 'dev-1', String name = '手机'}) =>
    SyncEnvelope(
      deviceId: deviceId,
      deviceName: name,
      exportedAt: DateTime.utc(2026, 12, 12, 10),
      rowCounts: const {'notes': 1},
      schemaVersion: 3,
      iterations: 1000,
      salt: 'c2FsdA==',
      nonce: 'bm9uY2U=',
      mac: 'bWFj',
      payload: 'cGF5bG9hZA==',
    );

void main() {
  late FakeDav dav;
  late WebDavSyncProvider provider;

  WebDavConfig config({
    String url = '',
    String user = 'u',
    String password = 'p',
  }) => WebDavConfig(
    baseUrl: url.isEmpty ? dav.base.toString() : url,
    username: user,
    password: password,
  );

  setUp(() async {
    dav = FakeDav();
    await dav.start();
    provider = WebDavSyncProvider(config: config());
  });

  tearDown(() async => dav.stop());

  test('写入时自动建目录，读回同一份包', () async {
    final text = encodeSyncEnvelope(envelope());
    await provider.writeLocal('dev-1', text);

    expect(dav.dirs.contains('/dav/paper_space/'), isTrue);
    expect(
      dav.files.keys.single,
      '/dav/paper_space/paper_space.dev-1.sync.json',
    );

    final all = await provider.readAll();
    expect(all.length, 1);
    expect(all.single.info.deviceId, 'dev-1');
    expect(all.single.text, text);
  });

  test('认证失败抛 SyncAuthException', () async {
    final bad = WebDavSyncProvider(config: config(password: 'wrong'));
    await expectLater(
      bad.writeLocal('dev-1', encodeSyncEnvelope(envelope())),
      throwsA(isA<SyncAuthException>()),
    );
  });

  test('非 .sync.json 文件与坏包被忽略', () async {
    dav.files['/dav/paper_space/readme.txt'] = 'hello';
    dav.files['/dav/paper_space/paper_space.bad.sync.json'] = 'not a package';
    await provider.writeLocal('dev-1', encodeSyncEnvelope(envelope()));
    final all = await provider.readAll();
    expect(all.length, 1);
    expect(all.single.info.deviceId, 'dev-1');
  });

  test('目录不存在时先建再列', () async {
    dav.dirs.clear();
    dav.dirs.add('/dav/');
    final all = await provider.readAll();
    expect(all, isEmpty);
    expect(dav.dirs.contains('/dav/paper_space/'), isTrue);
  });

  test('isReady 在目录可访问时为真', () async {
    await provider.writeLocal('dev-1', encodeSyncEnvelope(envelope()));
    expect(await provider.isReady(), isTrue);
  });

  test('isReady 在地址不完整时为假', () async {
    final empty = WebDavSyncProvider(
      config: config(user: '', password: ''),
    );
    expect(await empty.isReady(), isFalse);
  });

  test('WebDAV 地址只接受 HTTPS 或本机回环 http', () {
    expect(webDavUrlValidationError('https://dav.example.com/dav/'), isNull);
    expect(webDavUrlValidationError('http://127.0.0.1:1234/dav/'), isNull);
    expect(
      webDavUrlValidationError('http://dav.example.com/dav/'),
      contains('HTTPS'),
    );
    expect(
      webDavUrlValidationError('http://127.0.0.1.evil.example/dav/'),
      contains('HTTPS'),
    );
    expect(webDavUrlValidationError('ftp://dav.example.com/'), isNotNull);
    expect(webDavUrlValidationError(''), isNotNull);
  });

  test('拒绝非本机 HTTP WebDAV 配置，不发请求', () async {
    final insecure = WebDavSyncProvider(
      config: const WebDavConfig(
        baseUrl: 'http://dav.example.com/dav/',
        username: 'u',
        password: 'p',
      ),
    );
    await expectLater(
      insecure.writeLocal('dev-1', encodeSyncEnvelope(envelope())),
      throwsA(
        isA<SyncIoException>().having(
          (e) => e.message,
          'message',
          contains('HTTPS'),
        ),
      ),
    );
  });

  test('拒绝目录响应中指向其他站点的 href', () async {
    dav.files['/dav/paper_space/paper_space.dev-1.sync.json'] =
        encodeSyncEnvelope(envelope());
    dav.hrefOverride =
        'https://evil.example/dav/paper_space/paper_space.dev-1.sync.json';
    await expectLater(
      provider.readAll(),
      throwsA(
        isA<SyncIoException>().having(
          (e) => e.message,
          'message',
          contains('其他站点'),
        ),
      ),
    );
  });

  test('按设备 ID 删除旧包（不存在视为成功，非法 ID 拒绝）', () async {
    await provider.writeLocal('dev-1', encodeSyncEnvelope(envelope()));
    await provider.deletePackage('dev-1');
    expect(
      dav.files.containsKey('/dav/paper_space/paper_space.dev-1.sync.json'),
      isFalse,
    );
    await provider.deletePackage('dev-1');
    await expectLater(
      provider.deletePackage('../escape'),
      throwsA(isA<SyncFormatException>()),
    );
  });
}
