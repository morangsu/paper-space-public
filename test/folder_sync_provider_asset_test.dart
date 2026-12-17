import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/sync/folder_sync_provider.dart';
import 'package:paper_space/features/sync/sync_models.dart';

void main() {
  test('文件夹同步资产的写入/读回/覆盖/非法名', () async {
    final dir = await Directory.systemTemp.createTemp('paper-space-assets-');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final provider = FolderSyncProvider(directoryPath: dir.path);
    final name = 'practice_asset.${'c' * 64}.b64';
    expect(await provider.readAsset(name), isNull);
    await provider.writeAsset(name, 'first');
    expect(await provider.readAsset(name), 'first');
    await provider.writeAsset(name, 'second');
    expect(await provider.readAsset(name), 'second');
    expect(await provider.readAll(), isEmpty);
    await expectLater(
      provider.writeAsset('practice_asset.short.b64', 'x'),
      throwsA(isA<SyncFormatException>()),
    );
    await expectLater(
      provider.readAsset('../escape'),
      throwsA(isA<SyncFormatException>()),
    );
  });
}
