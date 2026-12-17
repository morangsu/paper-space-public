import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'host_sync_models.dart';
import 'sync_models.dart';
import 'sync_provider.dart';

/// GitHub / Gitee 仓库同步（用于「仅复习进度」包；仓库历史会累积每次加密包）。
///
/// 两个平台都用仓库 contents 接口：列目录、raw 读取、按旧 blob SHA 写入。
/// 差异：GitHub 新建和更新都用 PUT；Gitee 新建用 POST、更新用 PUT。
class HostSyncProvider implements SyncProvider, SyncAssetProvider {
  HostSyncProvider({
    required this.config,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final HostSyncConfig config;
  final Duration timeout;
  final http.Client _client;

  String get _label => config.label;

  @override
  String get id => config.host;

  @override
  String get label => _label;

  Map<String, String> get _headers => {
    if (config.host == syncHostGithub) ...{
      'accept': 'application/vnd.github+json',
      'x-github-api-version': '2022-11-28',
      'user-agent': 'paper-space-app',
    },
    'authorization': 'Bearer ${config.token}',
  };

  Uri _contentsUri(String path, {String? ref}) {
    final repo = config.normalizedRepo;
    final cleanPath = path.split('/').where((s) => s.isNotEmpty).toList();
    final segments = [...repo.split('/'), 'contents', ...cleanPath];
    final encoded = segments.map(Uri.encodeComponent).join('/');
    final query = <String, String>{
      if (ref != null && ref.isNotEmpty) 'ref': ref,
      if (config.host == syncHostGitee) 'access_token': config.token,
    };
    return Uri.parse('${config.apiBase}/repos/$encoded')
        .replace(queryParameters: query.isEmpty ? null : query);
  }

  Uri _repoUri() =>
      Uri.parse('${config.apiBase}/repos/${config.normalizedRepo}').replace(
        queryParameters: config.host == syncHostGitee
            ? {'access_token': config.token}
            : null,
      );

  Future<bool> _branchExists(String branch) async {
    final repo = config.normalizedRepo;
    final uri =
        Uri.parse(
          '${config.apiBase}/repos/$repo/branches/${Uri.encodeComponent(branch)}',
        ).replace(
          queryParameters: config.host == syncHostGitee
              ? {'access_token': config.token}
              : null,
        );
    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
      }
      return response.statusCode >= 200 && response.statusCode < 300;
    } on SyncAuthException {
      rethrow;
    } on TimeoutException {
      throw SyncIoException('$_label 检查分支超时');
    } on Exception {
      throw SyncIoException('$_label 不可达，检查网络或代理');
    }
  }

  @override
  Future<bool> isReady() async {
    if (!config.isComplete) return false;
    final branch = config.normalizedBranch;
    try {
      final response = await _client
          .get(
            _contentsUri(config.directoryPath, ref: branch),
            headers: _headers,
          )
          .timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
      }
      if (response.statusCode == 404) {
        // 目录可能还没建；但分支名写错也要明确判为不可用。
        final repoResponse = await _client
            .get(_repoUri(), headers: _headers)
            .timeout(timeout);
        if (repoResponse.statusCode == 401 || repoResponse.statusCode == 403) {
          throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
        }
        if (repoResponse.statusCode < 200 || repoResponse.statusCode >= 300) {
          return false;
        }
        return await _branchExists(branch);
      }
      return response.statusCode >= 200 && response.statusCode < 300;
    } on SyncAuthException {
      rethrow;
    } on TimeoutException {
      throw SyncIoException('$_label 连接超时');
    } on Exception {
      throw SyncIoException('$_label 不可达，检查网络或代理');
    }
  }

  @override
  Future<List<SyncStoredPackage>> readAll() async {
    final branch = config.normalizedBranch;
    final entries = await _listDirectory(config.directoryPath, branch);
    final packages = <SyncStoredPackage>[];
    for (final entry in entries) {
      final text = await _readFile(entry.path, branch);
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
    final branch = config.normalizedBranch;
    final path = config.pathForFile(deviceId);
    final content = base64Encode(utf8.encode(text));
    for (var attempt = 0; attempt < 2; attempt++) {
      final existing = await _statFile(path, branch);
      final message =
          'sync(${config.host}): $deviceId ${DateTime.now().toUtc().toIso8601String()}';
      final response = await _writeFile(
        path: path,
        branch: branch,
        content: content,
        sha: existing?.sha,
        message: message,
      );
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有写该仓库的权限');
      }
      if ((response.statusCode == 409 || response.statusCode == 422) &&
          attempt == 0) {
        // 另一台设备刚更新了同一个文件：重新读 SHA 再试一次。
        continue;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = utf8.decode(response.bodyBytes, allowMalformed: true);
        throw SyncIoException(
          describeHostHttpError(response.statusCode, body, _label),
        );
      }
      return;
    }
  }

  String _assetPath(String name) {
    if (!isPracticeAssetName(name)) {
      throw const SyncFormatException('非法刷题图片资产名');
    }
    final dir = config.directoryPath;
    return dir.isEmpty ? name : '$dir/$name';
  }

  @override
  Future<bool> hasAsset(String name) async {
    final path = _assetPath(name);
    return await _statFile(path, config.normalizedBranch) != null;
  }

  @override
  Future<String?> readAsset(String name) =>
      _readFile(_assetPath(name), config.normalizedBranch);

  @override
  Future<void> writeAsset(String name, String content) async {
    final path = _assetPath(name);
    final branch = config.normalizedBranch;
    final encoded = base64Encode(utf8.encode(content));
    for (var attempt = 0; attempt < 2; attempt++) {
      final existing = await _statFile(path, branch);
      final response = await _writeFile(
        path: path,
        branch: branch,
        content: encoded,
        sha: existing?.sha,
        message:
            'practice-asset(${config.host}): $name ${DateTime.now().toUtc().toIso8601String()}',
      );
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有写该仓库的权限');
      }
      if ((response.statusCode == 409 || response.statusCode == 422) &&
          attempt == 0) {
        continue;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = utf8.decode(response.bodyBytes, allowMalformed: true);
        throw SyncIoException(
          describeHostHttpError(response.statusCode, body, _label),
        );
      }
      return;
    }
  }

  Future<List<HostSyncFile>> _listDirectory(
    String directory,
    String branch,
  ) async {
    late http.Response response;
    try {
      response = await _client
          .get(_contentsUri(directory, ref: branch), headers: _headers)
          .timeout(timeout);
    } on TimeoutException {
      throw SyncIoException('$_label 列目录超时');
    } on Exception {
      throw SyncIoException('$_label 不可达，检查网络或代理');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
    }
    if (response.statusCode == 404) {
      // 区分「目录还没建」和「分支写错了」：后者要给明确提示。
      final exists = await _branchExists(branch);
      if (!exists) {
        throw SyncIoException('$_label 找不到分支「$branch」');
      }
      return const [];
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      throw SyncIoException(
        describeHostHttpError(response.statusCode, body, _label),
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) return const [];
    final result = <HostSyncFile>[];
    for (final row in decoded) {
      if (row is! Map) continue;
      final type = row['type'];
      final name = row['name'];
      final path = row['path'];
      final sha = row['sha'];
      if (type != 'file' || name is! String || path is! String) continue;
      if (!isSyncFileName(name)) continue;
      result.add(HostSyncFile(path: path, sha: sha is String ? sha : null));
    }
    return result;
  }

  Future<String?> _readFile(String path, String branch) async {
    // GitHub 的 raw 媒体类型在 ≤1MB 和 >1MB 都返回原始内容；
    // Gitee 的 contents 接口有 base64 content，大文件退回 download_url。
    if (config.host == syncHostGitee) {
      late http.Response response;
      try {
        response = await _client
            .get(_contentsUri(path, ref: branch), headers: _headers)
            .timeout(timeout);
      } on TimeoutException {
        throw SyncIoException('$_label 读取超时');
      } on Exception {
        throw SyncIoException('$_label 不可达，检查网络或代理');
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
      }
      if (response.statusCode == 404) return null;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SyncIoException(
          describeHostHttpError(
            response.statusCode,
            utf8.decode(response.bodyBytes, allowMalformed: true),
            _label,
          ),
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) {
        final raw = decoded['content'];
        if (raw is String && raw.trim().isNotEmpty) {
          try {
            return utf8.decode(base64Decode(raw.replaceAll('\n', '')));
          } on FormatException {
            // 继续尝试 download_url。
          }
        }
        final download = decoded['download_url'];
        if (download is String && download.isNotEmpty) {
          return _download(download, branch);
        }
      }
      return null;
    }
    return _download(
      _contentsUri(path, ref: branch).toString(),
      branch,
      raw: true,
    );
  }

  Future<String?> _download(
    String url,
    String branch, {
    bool raw = false,
  }) async {
    late http.Response response;
    try {
      final headers = {
        ..._headers,
        if (raw && config.host == syncHostGithub)
          'accept': 'application/vnd.github.raw+json',
      };
      response = await _client
          .get(Uri.parse(url), headers: headers)
          .timeout(timeout);
    } on TimeoutException {
      throw SyncIoException('$_label 读取超时');
    } on Exception {
      throw SyncIoException('$_label 不可达，检查网络或代理');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncIoException(
        describeHostHttpError(
          response.statusCode,
          utf8.decode(response.bodyBytes, allowMalformed: true),
          _label,
        ),
      );
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<HostSyncFile?> _statFile(String path, String branch) async {
    late http.Response response;
    try {
      response = await _client
          .get(_contentsUri(path, ref: branch), headers: _headers)
          .timeout(timeout);
    } on TimeoutException {
      throw SyncIoException('$_label 读取文件信息超时');
    } on Exception {
      throw SyncIoException('$_label 不可达，检查网络或代理');
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw SyncAuthException('$_label 拒绝了 Token，或 Token 没有读该仓库的权限');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncIoException(
        describeHostHttpError(
          response.statusCode,
          utf8.decode(response.bodyBytes, allowMalformed: true),
          _label,
        ),
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map && decoded['type'] == 'file') {
      final sha = decoded['sha'];
      return HostSyncFile(path: path, sha: sha is String ? sha : null);
    }
    return null;
  }

  Future<http.Response> _writeFile({
    required String path,
    required String branch,
    required String content,
    required String? sha,
    required String message,
  }) async {
    final uri = _contentsUri(path);
    final body = jsonEncode(<String, dynamic>{
      'message': message,
      'content': content,
      'branch': branch,
      'sha': ?sha,
      if (config.host == syncHostGitee) 'access_token': config.token,
    });
    final headers = {
      ..._headers,
      'content-type': 'application/json; charset=utf-8',
    };
    try {
      if (config.host == syncHostGitee) {
        final method = sha == null ? 'POST' : 'PUT';
        final request = http.Request(method, uri)
          ..headers.addAll(headers)
          ..body = body;
        return await _client
            .send(request)
            .timeout(timeout)
            .then(http.Response.fromStream);
      }
      return await _client
          .put(uri, headers: headers, body: body)
          .timeout(timeout);
    } on TimeoutException {
      throw SyncIoException('$_label 写入超时');
    } on Exception {
      throw SyncIoException('$_label 不可达，检查网络或代理');
    }
  }

  void close() => _client.close();
}
