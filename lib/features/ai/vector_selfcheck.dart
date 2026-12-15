import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'bge_embedder.dart';

/// 启动自检：在**当前构建**里跑一次 bge 推理，把结果写到外部存储。
///
/// 存在的理由：ONNX 在 release(AOT) 包里到底能不能跑，从外部测不到——
/// release 非 debuggable（run-as 被拒）、读 /proc 下的 maps 被 SELinux 挡住、
/// 也没注册 deep link。只有让应用自己跑一次并落盘，才拿得到可信结论。
///
/// 只在传入 --dart-define=vector_selfcheck=true 时执行，平时不跑。
/// 写的是外部存储（应用专属目录下的 files/），adb 可直接 pull，
/// 不需要 run-as。
const bool selfCheckEnabled = bool.fromEnvironment('vector_selfcheck');

Future<File?> runVectorSelfCheck() async {
  if (!selfCheckEnabled) return null;
  final report = <String, Object?>{};
  try {
    final dir = await getExternalStorageDirectory();
    final sw = Stopwatch()..start();
    final embedder = await BgeEmbedder.instance();
    report['load_ms'] = sw.elapsedMilliseconds;

    // 用两条语义相近、一条无关的文本，确认向量确实有区分度，
    // 而不是"能跑但输出全零"这种假通过。
    final a = await embedder.embed('线粒体是细胞的能量工厂');
    final b = await embedder.embed('细胞靠线粒体供能');
    final c = await embedder.embed('电压等于电流乘以电阻');

    var norm = 0.0;
    for (final x in a) {
      norm += x * x;
    }
    report['dim'] = a.length;
    report['l2_norm'] = norm;
    // 点积即余弦（已归一化）。
    var simRelated = 0.0;
    var simUnrelated = 0.0;
    for (var i = 0; i < a.length; i++) {
      simRelated += a[i] * b[i];
      simUnrelated += a[i] * c[i];
    }
    report['sim_related'] = simRelated;
    report['sim_unrelated'] = simUnrelated;
    report['ok'] = norm > 0.99 && norm < 1.01 && simRelated > simUnrelated;
    // 顺带把窗口安全区记下来：手势条/三键的底部留白到底是多少，
    // 从 adb 侧拿不到（dumpsys 只给 DisplayFrames），只能让应用自己报。
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    report['padding_bottom_dp'] = view.padding.bottom / view.devicePixelRatio;
    report['view_padding_bottom_dp'] =
        view.viewPadding.bottom / view.devicePixelRatio;
    report['dpr'] = view.devicePixelRatio;
    report['size'] = '${view.physicalSize.width}x${view.physicalSize.height}';
    report['build_mode'] = kReleaseMode
        ? 'release'
        : (kProfileMode ? 'profile' : 'debug');

    if (dir != null) {
      final f = File('${dir.path}/vector_selfcheck.json');
      await f.writeAsString(const JsonEncoder.withIndent('  ').convert(report));
      return f;
    }
    return null;
  } catch (e, st) {
    report['ok'] = false;
    report['error'] = '$e';
    report['stack'] = st.toString().split('\n').take(6).join('\n');
    try {
      final dir = await getExternalStorageDirectory();
      if (dir != null) {
        final f = File('${dir.path}/vector_selfcheck.json');
        await f.writeAsString(const JsonEncoder.withIndent('  ').convert(report));
        return f;
      }
    } catch (_) {
      // 有意降级：自检报告写外部存储失败时返回 null，不让自检本身抛错。
    }
    return null;
  }
}
