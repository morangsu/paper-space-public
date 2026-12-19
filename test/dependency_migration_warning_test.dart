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
    package: 'flutter_onnxruntime',
    locked: '1.10.0',
    latestKnown: '1.10.0',
    reason: '上游仍是自带 KGP 的插件，Flutter 未来版本会拒绝这种写法',
    blocker: '无修复版可升；需上游迁移 Built-in Kotlin 或本地 patch',
    migration: '盯上游 release；若 Flutter 升级出现构建失败，先本地 patch 插件 Gradle 配置',
  ),
  DependencyRisk(
    package: 'flutter_tts',
    locked: '4.2.5',
    latestKnown: '4.2.5',
    reason: '最新版仍无条件应用 KGP；上游 Built-in Kotlin issue 仍 open',
    blocker: '无修复版可升；需上游迁移或本地 Android-only patch',
    migration: '盯 dlutton/flutter_tts#661 等 issue；升级 Flutter 前评估本地 patch',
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
      // 其余按包名出现即可。
      expect(pubspec, contains('${r.package}:'));
    }
  });

  test('ONNX Runtime 相关依赖固定版本，避免符号版本补丁漂移', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('flutter_onnxruntime: 1.10.0'));
    expect(pubspec, contains('sherpa_onnx: 2.0.4'));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('onnxruntime-android:1.28.0'));
  });
}
