import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/sync/folder_sync_provider.dart';
import 'package:paper_space/features/sync/sync_models.dart';

void main() {
  test('文件夹同步按设备 ID 删除旧包，非法 ID 拒绝', () async {
    final dir = await Directory.systemTemp.createTemp('paper-space-folder-');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final provider = FolderSyncProvider(directoryPath: dir.path);
    final text = encodeSyncEnvelope(
      SyncEnvelope(
        deviceId: 'dev-1',
        deviceName: '手机',
        exportedAt: DateTime.utc(2026, 12, 17),
        rowCounts: const {'banks': 1},
        schemaVersion: 3,
        iterations: 1000,
        salt: 'c2FsdA==',
        nonce: 'bm9uY2U=',
        mac: 'bWFj',
        payload: 'cGF5bG9hZA==',
      ),
    );
    await provider.writeLocal('dev-1', text);
    expect(await provider.readAll(), hasLength(1));
    await provider.deletePackage('dev-1');
    expect(await provider.readAll(), isEmpty);
    await provider.deletePackage('dev-1');
    await expectLater(
      provider.deletePackage('../escape'),
      throwsA(isA<SyncFormatException>()),
    );
  });
}
