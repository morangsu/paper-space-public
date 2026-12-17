/// GitHub / Gitee 仓库同步的公共配置与工具。
const String syncHostGithub = 'github';
const String syncHostGitee = 'gitee';

const String _githubApiBase = 'https://api.github.com';
const String _giteeApiBase = 'https://gitee.com/api/v5';

class HostSyncFile {
  const HostSyncFile({required this.path, this.sha});

  final String path;
  final String? sha;
}

class HostSyncConfig {
  const HostSyncConfig({
    required this.host,
    required this.repo,
    this.branch = 'main',
    this.directory = '',
    required this.token,
    String? apiBase,
  }) : apiBase = apiBase ?? (host == syncHostGithub ? _githubApiBase : _giteeApiBase);

  final String host;
  final String repo;
  final String branch;
  final String directory;
  final String token;
  final String apiBase;

  bool get isComplete =>
      repo.trim().isNotEmpty &&
      repo.contains('/') &&
      branch.trim().isNotEmpty &&
      token.trim().isNotEmpty;

  String get normalizedRepo =>
      repo.trim().replaceAll(RegExp(r'^/+|/+$'), '');

  String get normalizedBranch => branch.trim();

  String get normalizedDirectory =>
      directory.trim().replaceAll(RegExp(r'^/+|/+$'), '');

  String pathForFile(String deviceId) {
    final name = 'paper_space.$deviceId.sync.json';
    final dir = normalizedDirectory;
    return dir.isEmpty ? name : '$dir/$name';
  }

  String get directoryPath => normalizedDirectory;

  String get label => host == syncHostGithub ? 'GitHub' : 'Gitee';
}

bool isSyncFileName(String name) =>
    name.startsWith('paper_space.') && name.endsWith('.sync.json');

String describeHostHttpError(int status, String body, String label) {
  if (status == 401 || status == 403) {
    return '$label 拒绝了 Token，或 Token 没有读写该仓库的权限';
  }
  if (status == 404) {
    return '$label 找不到仓库、分支或文件（请检查仓库名/分支/目录）';
  }
  if (status == 409) {
    return '$label 文件被其他设备更新了，请重试一次';
  }
  if (status == 422) {
    return '$label 拒绝了请求（可能是文件过大、分支不存在或缺少字段）';
  }
  final snippet = body.trim().replaceAll(RegExp(r'\s+'), ' ');
  final tail = snippet.length > 120 ? '${snippet.substring(0, 120)}…' : snippet;
  return '$label 请求失败（HTTP $status）${tail.isEmpty ? '' : '：$tail'}';
}

String hostLabelOf(String host) => host == syncHostGithub ? 'GitHub' : 'Gitee';