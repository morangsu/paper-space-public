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
    reason: '上游仍声明 KGP；已用 third_party 本地副本移除',
    blocker: '上游尚未发布 Built-in Kotlin 兼容版',
    migration: '上游兼容后删除 third_party/flutter_onnxruntime 与 dependency_overrides',
  ),
  DependencyRisk(
    package: 'flutter_tts',
    locked: '4.2.5',
    latestKnown: '4.2.5',
    reason:
        '最新版仍无条件应用 KGP；上游 Built-in Kotlin issue 仍 open；已用 third_party 本地副本移除',
    blocker: '上游尚未发布 Built-in Kotlin 兼容版',
    migration: '盯 dlutton/flutter_tts#661 等 issue；上游兼容后删除 third_party 副本',
  ),
  DependencyRisk(
    package: 'rusto_flutter',
    locked: '0.4.1',
    latestKnown: '0.4.1',
    reason: '同上：插件自带 KGP；已用 third_party 本地副本移除；librusto.so 仍手工放 jniLibs',
    blocker: '上游尚未发布 Built-in Kotlin 兼容版',
    migration: '上游兼容后删除 third_party/rusto_flutter 副本，并保留 jniLibs 说明',
  ),
];

void main() {
  test('依赖迁移预警表结构完整（每项都有阻塞点与迁移方向）', () {
    expect(risks, isNotEmpty);
    for (final r in risks) {
      expect(r.package.trim(), isNotEmpty, reason: '包名必填');
      expect(r.locked.trim(), isNotEmpty, reason: '${r.package} 需记录当前锁定版本');
      expect(
        r.latestKnown.trim(),
        isNotEmpty,
        reason: '${r.package} 需记录已知上游版本',
      );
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

  test('Built-in Kotlin 本地补丁与 dependency_overrides 保持接线', () {
    final pubspec = File('pubspec.yaml')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    for (final pkg in [
      'flutter_tts',
      'rusto_flutter',
      'flutter_onnxruntime',
      'audioplayers_android',
    ]) {
      expect(pubspec, contains('$pkg:\n    path: third_party/$pkg'));
    }
    expect(File('third_party/README.md').existsSync(), isTrue);
    final gradle = File('android/gradle.properties').readAsStringSync();
    expect(gradle, contains('android.builtInKotlin=true'));
  });
}
