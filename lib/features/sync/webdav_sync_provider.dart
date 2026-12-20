import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'sync_models.dart';
import 'sync_provider.dart';

/// 本机回环地址允许 http，方便本地测试与调试；其他地址必须 HTTPS。
bool isLoopbackWebDavHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[') && h.endsWith(']')) {
    h = h.substring(1, h.length - 1);
  }
  if (h == 'localhost' || h == '::1') return true;
  final parts = h.split('.');
  if (parts.length != 4) return false;
  for (final part in parts) {
    if (part.isEmpty || !RegExp(r'^\d{1,3}$').hasMatch(part)) return false;
    final n = int.parse(part);
    if (n < 0 || n > 255) return false;
  }
  return parts[0] == '127';
}

/// WebDAV 地址校验：拒绝明文 HTTP 和缺少主机名的地址。
String? webDavUrlValidationError(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return 'WebDAV 地址不能为空';
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return 'WebDAV 地址格式不对';
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    return 'WebDAV 地址要以 https:// 开头';
  }
  if (scheme == 'http' && !isLoopbackWebDavHost(uri.host)) {
    return 'WebDAV 需要 HTTPS 地址（明文 HTTP 会暴露账号密码）';
  }
  return null;
}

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
class WebDavSyncProvider implements SyncProvider, SyncPackageDeleter {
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

  Uri get directoryUri {
    final uri = Uri.tryParse('${config.normalizedBase}${config.directory}/');
    if (uri == null) {
      throw const SyncIoException('WebDAV 地址或同步目录格式不对');
    }
    return uri;
  }

  Uri fileUri(String deviceId) =>
      Uri.parse('${directoryUri}paper_space.$deviceId$suffix');

  /// 每个真正发出的请求都校验协议和同源，防止旧配置、恶意 PROPFIND href
  /// 把 Basic Auth 带到明文 HTTP 或其他站点。
  Uri _requireSecureUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' &&
        !(scheme == 'http' && isLoopbackWebDavHost(uri.host))) {
      throw const SyncIoException('WebDAV 需要 HTTPS 地址（明文 HTTP 会暴露账号密码）');
    }
    final base = Uri.tryParse(config.normalizedBase);
    if (base == null || base.host.isEmpty) {
      throw const SyncIoException('WebDAV 地址格式不对');
    }
    if (uri.host.toLowerCase() != base.host.toLowerCase() ||
        _effectivePort(uri) != _effectivePort(base)) {
      throw const SyncIoException('WebDAV 返回了其他站点的地址，已拒绝');
    }
    return uri;
  }

  static int _effectivePort(Uri uri) {
    if (uri.hasPort) return uri.port;
    return uri.scheme.toLowerCase() == 'https' ? 443 : 80;
  }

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
    final uri = _requireSecureUri(fileUri(deviceId));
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
  Future<void> deletePackage(String deviceId) async {
    if (!isSafeSyncDeviceId(deviceId)) {
      throw const SyncFormatException('非法设备标识');
    }
    await _ensureDirectory();
    final uri = _requireSecureUri(fileUri(deviceId));
    late http.Response response;
    try {
      response = await _client
          .delete(uri, headers: _authHeaders)
          .timeout(timeout);
    } on TimeoutException {
      throw const SyncIoException('WebDAV 删除旧同步包超时');
    } on Exception {
      throw const SyncIoException('WebDAV 删除旧同步包失败');
    }
    if (response.statusCode == 404) return;
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SyncAuthException('WebDAV 账号或应用密码不对');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncIoException('WebDAV 删除旧同步包被拒（HTTP ${response.statusCode}）');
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
    final uri = _requireSecureUri(directoryUri);
    late http.Response response;
    try {
      response = await _client
          .send(
            http.Request('PROPFIND', uri)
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
    final secureUri = _requireSecureUri(uri);
    late http.Response response;
    try {
      response = await _client
          .get(secureUri, headers: _authHeaders)
          .timeout(timeout);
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
    final secureUri = _requireSecureUri(uri);
    try {
      final response = await _client
          .send(
            http.Request('PROPFIND', secureUri)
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
    final secureUri = _requireSecureUri(uri);
    try {
      final response = await _client
          .send(http.Request('MKCOL', secureUri)..headers.addAll(_authHeaders))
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
    Uri parsed;
    try {
      parsed = Uri.parse(href);
    } on FormatException {
      throw const SyncIoException('WebDAV 返回了非法地址');
    }
    if (parsed.hasScheme) return _requireSecureUri(parsed);
    final base = Uri.parse(config.normalizedBase);
    if (href.startsWith('/')) {
      return _requireSecureUri(
        Uri(
          scheme: base.scheme,
          host: base.host,
          port: base.hasPort ? base.port : null,
          path: href,
        ),
      );
    }
    return _requireSecureUri(base.resolve(href));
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
