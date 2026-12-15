import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// UI 掉帧测量的**读数层**。
///
/// 为什么不用 `dumpsys gfxinfo`：Flutter 走自己的渲染管线（Impeller/Vulkan），
/// 帧统计不进 Android 的 HWUI 计数组。这台机器上 `gfxinfo reset` 之后
/// 滚了 6 屏，读回来是「Total frames rendered: 0」——不是没掉帧，是**根本没记**。
///
/// 为什么落文件而不是打 logcat：这台 vivo 上 logcat 会**间歇性收不到应用的
/// `I flutter` 行**（同一份包，18:13 有、18:18 之后一行都没有，system 缓冲
/// 正常）。测量工具依赖一个会静默丢数据的通道，本身就成了不可信源。
///
/// 打开方式：`flutter build apk --profile --dart-define=frame_trace=true`。
/// 关掉就是编译期常量 false，一行不执行。
const bool frameTraceEnabled = bool.fromEnvironment('frame_trace');

/// 一帧的预算（60Hz）。>16667us 就是丢了一帧。
const int kFrameBudgetUs = 16667;

File? _out;

/// 挂上逐帧采样，每 60 帧或每 2 秒把缓冲区刷进
/// `<external files>/frames.txt`（adb 可直接 pull，不需要 run-as）。
Future<void> installFrameTrace() async {
  if (!frameTraceEnabled) return;
  try {
    final dir = await getExternalStorageDirectory();
    if (dir == null) return;
    await dir.create(recursive: true);
    _out = File('${dir.path}/frames.txt');
    // 每次启动清空：不同变体的数据不能混在一个文件里。
    await _out!.writeAsString('# frame trace start ${DateTime.now()}\n');
  } catch (e) {
    debugPrint('[frame] init failed: $e');
    return;
  }

  final sw = Stopwatch()..start();
  final buffer = <String>[];
  var flushing = false;

  Future<void> flush() async {
    if (flushing || buffer.isEmpty || _out == null) return;
    flushing = true;
    final chunk = buffer.join('\n');
    buffer.clear();
    try {
      await _out!.writeAsString('$chunk\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // 有意降级：写失败就算了——这是测量工具，不能反过来影响被测对象。
    } finally {
      flushing = false;
    }
  }

  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      // 每行带墙钟毫秒：adb 侧按墙钟切场景（哪几秒在滚动、哪几秒在切页），
      // 只靠相对 t 的话，设备上的 sleep 抖动会让场景边界对不上。
      buffer.add(
        'now=${DateTime.now().millisecondsSinceEpoch} '
        't=${sw.elapsedMilliseconds} '
        'build=${t.buildDuration.inMicroseconds} '
        'raster=${t.rasterDuration.inMicroseconds}',
      );
    }
    if (buffer.length >= 60) unawaited(flush());
  });

  // 空闲时也刷一次：停手之后最后几帧不能留在内存里丢掉。
  Timer.periodic(const Duration(seconds: 2), (_) => unawaited(flush()));
  debugPrint('[frame] trace -> ${_out!.path}');
}

/// 把手势滚动活动标进帧流。
///
/// 只在 frame_trace 构建里插一层 NotificationListener，其它构建原样返回 child
/// （编译期常量判断，不加任何开销）。
class ScrollActivityProbe extends StatelessWidget {
  const ScrollActivityProbe({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!frameTraceEnabled) return child;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollStartNotification) {
          frameTraceMark('scroll-start');
        } else if (n is ScrollEndNotification) {
          frameTraceMark('scroll-end');
        }
        return false;
      },
      child: child,
    );
  }
}

/// 在帧流里打一条场景分隔线。
///
/// 为什么需要它：靠 adb 侧的 sleep 猜「哪几秒在滚动」不可靠——
/// 同一个脚本两次跑，场景边界能差 2 秒（真机实测）。标在应用里就没这个问题：
/// 标记与帧是同一个时钟、同一段代码路径写出来的。
void frameTraceMark(String label) {
  if (!frameTraceEnabled || _out == null) return;
  // 标记也走追加写、立刻 flush：标记丢了就等于整段数据没法归段。
  unawaited(
    _out!
        .writeAsString(
          'mark=$label now=${DateTime.now().millisecondsSinceEpoch}\n',
          mode: FileMode.append,
          flush: true,
        )
        .catchError((Object _) => _out!),
  );
}
