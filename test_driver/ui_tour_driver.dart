import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// 真机巡检截图驱动：把 App 内 takeScreenshot 的字节直接写到宿主 .shots/device/。
Future<void> main() async {
  // 默认写 .shots/device；做断点巡检时用 SHOT_DIR 指到别的目录，避免覆盖真机基线。
  final outDir = Directory(Platform.environment['SHOT_DIR'] ??
      'E:/HarnessWorkspace/harness/paper_space/.shots/device');
  await outDir.create(recursive: true);
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      await File('${outDir.path}/$name.png').writeAsBytes(bytes);
      return true;
    },
  );
}
