import 'package:flutter/services.dart';

/// `setAlarmClock` 原生通道的 Dart 封装（v3.13）。
///
/// 为什么绕过 flutter_local_notifications：它只能走 `setExact*`，
/// 而真机实测非精确模式会被省电策略吞掉、精确模式又要用户手开权限。
/// `setAlarmClock` 是闹钟级调度：系统在状态栏显示「下一个闹钟」，
/// Doze 与多数 ROM 的省电策略都对它让路。
class AlarmClockChannel {
  const AlarmClockChannel();

  static const _channel = MethodChannel('paper_space/alarm_clock');

  /// 排一个闹钟。返回系统是否真的允许精确闹钟。
  ///
  /// 排不上就抛异常，让调用方能明确告诉用户，而不是假装成功。
  Future<bool> schedule({
    required DateTime at,
    required String title,
    required String body,
  }) async {
    final ok = await _channel.invokeMethod<bool>('schedule', {
      'atMillis': at.millisecondsSinceEpoch,
      'title': title,
      'body': body,
    });
    return ok ?? false;
  }

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  /// 系统当前是否允许精确闹钟（Android 12+ 需要）。
  Future<bool> canScheduleExact() async {
    final ok = await _channel.invokeMethod<bool>('canScheduleExact');
    return ok ?? false;
  }

  /// 立刻发一条，用于设置页的「试一下」。
  Future<void> notifyNow({required String title, required String body}) =>
      _channel.invokeMethod<void>('notifyNow', {
        'title': title,
        'body': body,
      });
}
