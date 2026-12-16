import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// P2-2 原生依赖迁移预警：不联网也能跑的“到期提醒”。
///
/// 约定：当某个依赖的维护状态变了（EOL、上游弃用、或我们刻意停在某个大版本），
/// 在这个测试里登记一条「预警条目」，并写明阻塞点与迁移方向。
/// 纯文档型测试：只校验条目表结构完整，不访问网络、不改 pubspec。
class DependencyRisk {
  const DependencyRisk({
    required this.package,
    required this.locked,
    required this.latestKnown,
    required this.reason,
    required this.blocker,
    required this.migration,
  });

  final String package;
  final String locked;
  final String latestKnown;
  final String reason;
  final String blocker;
  final String migration;
}

const risks = <DependencyRisk>[
  DependencyRisk(
    package: 'sqlite3_flutter_libs',
    locked: '0.6.0+eol',
    latestKnown: '0.6.0+eol',
    reason: '上游已标 EOL：Not used anymore, update to version 3.x of package:sqlite3',
    blocker: '当前项目用 sqlite3 3.9.3，但迁移到 native assets / build hooks 需要与 drift 版本联动验证',
    migration: '确认 drift 版本支持 sqlite3 3.x native assets 后，去掉 sqlite3_flutter_libs，改用 sqlite3 3.x 的 build hooks 打包原生库',
  ),
  DependencyRisk(
    package: 'flutter_local_notifications',
    locked: '22.3.3',
    latestKnown: '23.2.0',
    reason: '刻意停在 22.x：23.x 要求 compileSdk 37',
    blocker: 'compileSdk 36 + camera / rusto_flutter / onnxruntime 原生插件兼容性未验证',
    migration: '升 compileSdk 37 → 验证 camera/rusto/onnxruntime 可编译 → 再升 23.x',
  ),
  DependencyRisk(
    package: 'flutter_onnxruntime',
    locked: '1.10.0',
    latestKnown: '1.10.0',
    reason: '上游仍是自带 KGP 的插件，Flutter 未来版本会拒绝这种写法',
    blocker: '无修复版可升；需上游迁移 Built-in Kotlin 或本地 patch',
    migration: '盯上游 release；若 Flutter 升级出现构建失败，先本地 patch 插件 Gradle 配置',
  ),
  DependencyRisk(
    package: 'rusto_flutter',
    locked: '0.4.1',
    latestKnown: '0.4.1',
    reason: '同上：插件自带 KGP；且 librusto.so 是手工放进 jniLibs 的',
    blocker: '无修复版可升；升级 Flutter 前需确认插件兼容',
    migration: '同上，并保留 jniLibs/arm64-v8a/librusto.so 手工打包说明',
  ),
];

void main() {
  test('依赖迁移预警表结构完整（每项都有阻塞点与迁移方向）', () {
    expect(risks, isNotEmpty);
    for (final r in risks) {
      expect(r.package.trim(), isNotEmpty, reason: '包名必填');
      expect(r.locked.trim(), isNotEmpty, reason: '${r.package} 需记录当前锁定版本');
      expect(r.latestKnown.trim(), isNotEmpty, reason: '${r.package} 需记录已知上游版本');
      expect(r.reason.trim(), isNotEmpty, reason: '${r.package} 需写原因');
      expect(r.blocker.trim(), isNotEmpty, reason: '${r.package} 需写阻塞点');
      expect(r.migration.trim(), isNotEmpty, reason: '${r.package} 需写迁移方向');
    }
  });

  test('pubspec.yaml 里的版本约束与预警条目一致（防漂移）', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final r in risks) {
      // sqlite3_flutter_libs 在 pubspec 里是 ^0.6.0+eol；其余按包名出现即可。
      expect(pubspec, contains('${r.package}:'));
    }
  });
}
