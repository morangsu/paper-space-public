import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// P2-5：集成测试纳入常规流程的最小保障。
///
/// 真机用例无法在 CI（无设备）上跑，但至少保证：
/// 1) 仓库里的 integration_test 目标清单与文档记录一致；
/// 2) 每个目标都初始化了 IntegrationTestWidgetsFlutterBinding；
/// 3) CI 的 analyze 步骤会编译检查它们（Flutter 的 analyze 覆盖 integration_test/）。
void main() {
  const expected = <String>[
    'ai_recall_e2e_test.dart',
    'ann_scale_test.dart',
    'bge_scale_test.dart',
    'bge_bench_test.dart',
    'bge_index_test.dart',
    'bge_stress_test.dart',
    'perf_test.dart',
    'ui_tour_test.dart',
  ];

  test('integration_test 目标清单完整且都注册了集成测试绑定', () {
    final dir = Directory('integration_test');
    expect(dir.existsSync(), isTrue);
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('_test.dart'))
        .map((f) => f.uri.pathSegments.last)
        .toSet();
    for (final name in expected) {
      expect(files, contains(name), reason: '缺少集成测试目标 $name');
      final text = File('integration_test/$name').readAsStringSync();
      expect(
        text,
        contains('IntegrationTestWidgetsFlutterBinding.ensureInitialized'),
        reason: '$name 必须初始化集成测试绑定',
      );
    }
    // 不限制新增文件，但清单里不能有已删除的。
    expect(files.length, greaterThanOrEqualTo(expected.length));
  });

  test('集成测试验收记录文档存在并覆盖主要目标', () {
    final doc = File('docs/集成测试验收记录.md');
    expect(doc.existsSync(), isTrue, reason: 'P2-5 需要固定的验收记录文档');
    final text = doc.readAsStringSync();
    for (final name in ['ui_tour_test', 'perf_test', 'ann_scale_test', 'bge_scale_test']) {
      expect(text, contains(name), reason: '验收记录需覆盖 $name');
    }
  });
}
