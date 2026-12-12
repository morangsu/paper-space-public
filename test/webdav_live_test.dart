import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/webdav_sync_provider.dart';

/// 真实 WebDAV 往返。凭据只从环境变量读，绝不写进仓库：
///   SYNC_DAV_URL / SYNC_DAV_USER / SYNC_DAV_PASS
/// 用独立子目录，避免污染用户已有的同步目录。
void main() {
  final url = Platform.environment['SYNC_DAV_URL'] ?? '';
  final user = Platform.environment['SYNC_DAV_USER'] ?? '';
  final pass = Platform.environment['SYNC_DAV_PASS'] ?? '';
  final configured = url.isNotEmpty && user.isNotEmpty && pass.isNotEmpty;

  test('真实 WebDAV：建目录 → PUT → PROPFIND → GET', () async {
    final config = WebDavConfig(
      baseUrl: url,
      username: user,
      password: pass,
      directory: 'paper_space_dsh',
    );
    final provider = WebDavSyncProvider(config: config);

    expect(await provider.isReady(), isTrue, reason: '目录应该能被 PROPFIND 到');

    final text = encodeSyncEnvelope(
      SyncEnvelope(
        deviceId: 'dsh-test-1',
        deviceName: 'dsh',
        exportedAt: DateTime.utc(2026, 12, 12, 10, 30),
        rowCounts: const {'notes': 0, 'cards': 0},
        schemaVersion: 3,
        iterations: 1000,
        salt: 'c2FsdA==',
        nonce: 'bm9uY2U=',
        mac: 'bWFj',
        payload: 'cGF5bG9hZA==',
      ),
    );
    await provider.writeLocal('dsh-test-1', text);

    final all = await provider.readAll();
    expect(
      all.where((pkg) => pkg.info.deviceId == 'dsh-test-1'),
      isNotEmpty,
      reason: 'PUT 之后 PROPFIND + GET 应该能读回同一份包',
    );

    // 尽力清理；坚果云对 app password 常拒绝 DELETE，失败就留给用户删。
    final token = base64Encode(utf8.encode('$user:$pass'));
    final response = await http.delete(
      provider.fileUri('dsh-test-1'),
      headers: {'authorization': 'Basic $token'},
    );
    // ignore: avoid_print
    print('cleanup DELETE → ${response.statusCode}');
  }, skip: configured ? false : '未设置 SYNC_DAV_URL/USER/PASS，跳过真实 WebDAV 测试');
}
