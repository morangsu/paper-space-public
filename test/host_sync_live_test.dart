import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:paper_space/features/sync/host_sync_models.dart';
import 'package:paper_space/features/sync/host_sync_provider.dart';
import 'package:paper_space/features/sync/sync_models.dart';

/// 真实 GitHub 私有仓库往返。凭据只从环境变量读，绝不写进仓库：
///   SYNC_GITHUB_REPO=owner/repo
///   SYNC_GITHUB_TOKEN=...
///   SYNC_GITHUB_BRANCH=main（可选）
/// 在独立目录 paper_space_dsh_live/ 里新建、读取、更新后删除测试包。
void main() {
  final token = Platform.environment['SYNC_GITHUB_TOKEN'] ?? '';
  final repo = Platform.environment['SYNC_GITHUB_REPO'] ?? '';
  final branch = Platform.environment['SYNC_GITHUB_BRANCH'] ?? 'main';
  final configured = token.isNotEmpty && repo.isNotEmpty;
  final directory = 'paper_space_dsh_live';
  final deviceId = 'dsh-live-1';

  HostSyncConfig config() => HostSyncConfig(
        host: syncHostGithub,
        repo: repo,
        branch: branch,
        directory: directory,
        token: token,
      );

  String envelopeText(DateTime exportedAt, String marker) => encodeSyncEnvelope(
        SyncEnvelope(
          deviceId: deviceId,
          deviceName: 'dsh-live',
          exportedAt: exportedAt,
          rowCounts: const {'cards': 1},
          schemaVersion: 8,
          iterations: 1000,
          salt: 'c2FsdA==',
          nonce: 'bm9uY2U=',
          mac: 'bWFj',
          payload: base64Encode(utf8.encode('{"marker":"$marker"}')),
          scope: syncScopeProgress,
          version: progressEnvelopeVersion,
        ),
      );

  Future<void> cleanup(String path) async {
    final headers = {
      'accept': 'application/vnd.github+json',
      'authorization': 'Bearer $token',
      'x-github-api-version': '2022-11-28',
      'user-agent': 'paper-space-app',
    };
    final uri = Uri.parse(
      'https://api.github.com/repos/$repo/contents/$path?ref=$branch',
    );
    final current = await http.get(uri, headers: headers);
    if (current.statusCode == 404) return;
    if (current.statusCode >= 200 && current.statusCode < 300) {
      final decoded = jsonDecode(utf8.decode(current.bodyBytes));
      final sha = decoded is Map ? decoded['sha'] as String? : null;
      if (sha != null) {
        final response = await http.delete(
          Uri.parse('https://api.github.com/repos/$repo/contents/$path'),
          headers: {...headers, 'content-type': 'application/json'},
          body: jsonEncode({
            'message': 'test: cleanup paper space live sync fixture',
            'sha': sha,
            'branch': branch,
          }),
        );
        // ignore: avoid_print
        print('cleanup DELETE → ${response.statusCode}');
      }
    }
  }

  test('真实 GitHub 私有仓库：新建 → 读取 → 更新 → 清理', () async {
    final provider = HostSyncProvider(config: config());
    final filePath = '$directory/paper_space.$deviceId.sync.json';
    addTearDown(() => provider.close());
    addTearDown(() => cleanup(filePath));

    expect(await provider.isReady(), isTrue, reason: '仓库、分支与 Token 应当可用');

    final first = envelopeText(DateTime.utc(2026, 12, 16, 8), 'first');
    await provider.writeLocal(deviceId, first);
    final afterFirst = await provider.readAll();
    final firstPeer = afterFirst.where((p) => p.info.deviceId == deviceId).toList();
    // 仓库里可能保留着其他设备/上次运行的包，按本设备过滤后再断言。
    expect(firstPeer, isNotEmpty);
    expect(firstPeer.any((p) => p.text == first), isTrue);
    expect(firstPeer.first.info.scope, syncScopeProgress);
    expect(firstPeer.first.info.summary, contains('仅进度'));

    final second = envelopeText(DateTime.utc(2026, 12, 16, 9), 'second');
    await provider.writeLocal(deviceId, second);
    final afterSecond = await provider.readAll();
    final secondPeer = afterSecond.where((p) => p.info.deviceId == deviceId).toList();
    expect(secondPeer.any((p) => p.text == second), isTrue);
    expect(secondPeer.any((p) => p.info.exportedAt.toUtc() == DateTime.utc(2026, 12, 16, 9)), isTrue);
  }, skip: configured ? false : '未设置 SYNC_GITHUB_REPO/TOKEN，跳过真实 GitHub 同步测试');
}
