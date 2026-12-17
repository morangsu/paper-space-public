import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'sync_models.dart';
import 'sync_provider.dart';

/// WebDAV 配置：地址 + 账号 + 应用密码（坚果云/Nextcloud 都走这套）。
class WebDavConfig {
  const WebDavConfig({
    required this.baseUrl,
    required this.username,
    required this.password,
    this.directory = 'paper_space',
  });

  final String baseUrl;
  final String username;
  final String password;
  final String directory;

  String get normalizedBase =>
      baseUrl.trim().endsWith('/') ? baseUrl.trim() : '${baseUrl.trim()}/';

  bool get isComplete =>
      baseUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  WebDavConfig copyWith({
    String? baseUrl,
    String? username,
    String? password,
    String? directory,
  }) => WebDavConfig(
    baseUrl: baseUrl ?? this.baseUrl,
    username: username ?? this.username,
    password: password ?? this.password,
    directory: directory ?? this.directory,
  );
}

/// 真实的 WebDAV 介质：PUT 写、GET 读、PROPFIND 列目录、MKCOL 建目录。
///
/// 目录按 paper_space/ 固定，每台设备各一份包，互不覆盖；HTTP 层只做这一件事，
/// 加密与合并仍在 SyncService/SyncMergeService 里，与服务端无关。
class WebDavSyncProvider implements SyncProvider, SyncAssetProvider {
  WebDavSyncProvider({
    required this.config,
    http.Client? client,
    this.timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client();

  final WebDavConfig config;
  final Duration timeout;
  final http.Client _client;

  static const String suffix = '.sync.json';

  @override
  String get id => 'webdav';

  @override
  String get label => 'WebDAV';

  Map<String, String> get _authHeaders {
    final token = base64Encode(
      utf8.encode('${config.username}:${config.password}'),
    );
    return {'authorization': 'Basic $token'};
  }

  Uri get directoryUri =>
      Uri.parse('${config.normalizedBase}${config.directory}/');

  Uri fileUri(String deviceId) =>
      Uri.parse('${directoryUri}paper_space.$deviceId$suffix');

  @override
  Future<bool> isReady() async {
    if (!config.isComplete) return false;
    try {
      // 顺手把同步目录建好：「测试连接」通过之后就能直接同步，不必再点一次。
      await _ensureDirectory();
      return true;
    } on Exception {
      return false;
    }
  }

  @override
  Future<List<SyncStoredPackage>> readAll() async {
    await _ensureDirectory();
    final hrefs = await _list();
    final packages = <SyncStoredPackage>[];
    for (final href in hrefs) {
      final uri = _resolve(href);
      final text = await _get(uri);
      if (text == null) continue;
      final info = SyncRemoteInfo.tryParse(text);
      if (info == null) continue;
      packages.add(SyncStoredPackage(info: info, text: text));
    }
    packages.sort((a, b) => b.info.exportedAt.compareTo(a.info.exportedAt));
    return packages;
  }

  @override
  Future<void> writeLocal(String deviceId, String text) async {
    await _ensureDirectory();
    final uri = fileUri(deviceId);
    late http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {..._authHeaders, 'content-type': 'application/json'},
            body: utf8.encode(text),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const SyncIoException('WebDAV 写入超时，检查网络或换小一点的库再试');
    } on Exception {
      throw const SyncIoException('WebDAV 写入失败，检查地址与网络');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncIoException('WebDAV 写入被拒（HTTP ${response.statusCode}）');
    }
  }

  @override
  Future<bool> hasAsset(String name) async {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    await _ensureDirectory();
    final status = await _propfind(Uri.parse('$directoryUri$name'));
    if (status == 207 || status == 200) return true;
    if (status == 404) return false;
    if (status == 401 || status == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    throw SyncIoException('WebDAV 探测刷题图片失败（HTTP $status）');
  }

  @override
  Future<String?> readAsset(String name) async {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    await _ensureDirectory();
    return _get(Uri.parse('$directoryUri$name'));
  }

  @override
  Future<void> writeAsset(String name, String content) async {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    await _ensureDirectory();
    final uri = Uri.parse('$directoryUri$name');
    late http.Response response;
    try {
      response = await _client
          .put(
            uri,
            headers: {
              ..._authHeaders,
              'content-type': 'text/plain; charset=utf-8',
            },
            body: utf8.encode(content),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const SyncIoException('WebDAV 写入刷题图片超时');
    } on Exception {
      throw const SyncIoException('WebDAV 写入刷题图片失败');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncIoException('WebDAV 写入刷题图片被拒（HTTP ${response.statusCode}）');
    }
  }

  Future<void> _ensureDirectory() async {
    final status = await _propfind(directoryUri);
    if (status == 207 || status == 200) return;
    if (status == 404) {
      final created = await _mkcol(directoryUri);
      if (created >= 200 && created < 300) return;
      if (created == 405) return; // 已存在
      if (created == 401 || created == 403) {
        throw const SyncAuthException('WebDAV 账号没有建目录权限');
      }
      throw SyncIoException('WebDAV 建目录失败（HTTP $created）');
    }
    if (status == 401 || status == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    if (status == 409) {
      throw const SyncIoException('WebDAV 父目录不存在（地址路径不对）');
    }
    throw SyncIoException('WebDAV 不可达（HTTP $status）');
  }

  Future<List<String>> _list() async {
    late http.Response response;
    try {
      response = await _client
          .send(
            http.Request('PROPFIND', directoryUri)
              ..headers.addAll({..._authHeaders, 'depth': '1'})
              ..body = _propfindBody,
          )
          .timeout(timeout)
          .then(http.Response.fromStream);
    } on TimeoutException {
      throw const SyncIoException('WebDAV 列目录超时');
    } on Exception {
      throw const SyncIoException('WebDAV 列目录失败，检查地址与网络');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    if (response.statusCode != 207 && response.statusCode != 200) {
      throw SyncIoException('WebDAV 列目录被拒（HTTP ${response.statusCode}）');
    }
    final hrefs = <String>[];
    try {
      final doc = XmlDocument.parse(utf8.decode(response.bodyBytes));
      // 按 local name 匹配：坚果云与 Nextcloud 都会带 DAV: 前缀（d:response / D:response）。
      for (final element in doc.descendants.whereType<XmlElement>()) {
        if (element.name.local != 'response') continue;
        String? href;
        for (final child in element.descendants.whereType<XmlElement>()) {
          if (child.name.local == 'href') {
            href = child.innerText.trim();
            break;
          }
        }
        if (href == null || href.isEmpty) continue;
        if (!href.endsWith(suffix)) continue;
        hrefs.add(href);
      }
    } on XmlParserException {
      throw const SyncIoException('WebDAV 返回的目录列表不是合法 XML');
    }
    return hrefs;
  }

  Future<String?> _get(Uri uri) async {
    late http.Response response;
    try {
      response = await _client.get(uri, headers: _authHeaders).timeout(timeout);
    } on TimeoutException {
      throw const SyncIoException('WebDAV 读取超时');
    } on Exception {
      throw const SyncIoException('WebDAV 读取失败，检查地址与网络');
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    if (response.statusCode != 200) {
      throw SyncIoException('WebDAV 读取被拒（HTTP ${response.statusCode}）');
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<int> _propfind(Uri uri) async {
    try {
      final response = await _client
          .send(
            http.Request('PROPFIND', uri)
              ..headers.addAll({..._authHeaders, 'depth': '0'})
              ..body = _propfindBody,
          )
          .timeout(timeout)
          .then(http.Response.fromStream);
      return response.statusCode;
    } on TimeoutException {
      throw const SyncIoException('WebDAV 探测超时');
    } on Exception {
      throw const SyncIoException('WebDAV 不可达，检查地址与网络');
    }
  }

  Future<int> _mkcol(Uri uri) async {
    try {
      final response = await _client
          .send(http.Request('MKCOL', uri)..headers.addAll(_authHeaders))
          .timeout(timeout)
          .then(http.Response.fromStream);
      return response.statusCode;
    } on TimeoutException {
      throw const SyncIoException('WebDAV 建目录超时');
    } on Exception {
      throw const SyncIoException('WebDAV 建目录失败');
    }
  }

  /// href 可能是绝对路径（/dav/paper_space/x.json）也可能带主机名。
  /// 以 / 开头的是「主机根路径」，要贴回 origin 而不是 base path，否则会重复一层 /dav/。
  Uri _resolve(String href) {
    final parsed = Uri.parse(href);
    if (parsed.hasScheme) return parsed;
    final base = Uri.parse(config.normalizedBase);
    if (href.startsWith('/')) {
      return Uri(
        scheme: base.scheme,
        host: base.host,
        port: base.hasPort ? base.port : null,
        path: href,
      );
    }
    return base.resolve(href);
  }

  static const String _propfindBody = '''<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:getcontentlength/>
    <d:getlastmodified/>
    <d:resourcetype/>
  </d:prop>
</d:propfind>''';

  void close() => _client.close();
}
