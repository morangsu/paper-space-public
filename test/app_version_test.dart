import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/settings/export_service.dart';

/// 导出包里的 app_version 必须跟 pubspec.yaml 的 version 一致。
/// 以前写死成 1.0.0+1，v3.18 导出的备份仍标着 1.0.0+1（优化清单 P0-3）。
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  String pubspecVersion() {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    return line.substring('version:'.length).trim();
  }

  test('导出包的 app_version 与 pubspec 当前版本一致', () async {
    final pkg = await ExportService(db).buildPackage();
    final expected = pubspecVersion();
    expect(pkg['app_version'], expected);
    expect((pkg['manifest'] as Map)['app_version'], expected);
  });
}
