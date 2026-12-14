import 'dart:io';

import 'package:drift/drift.dart' show Variable;

import '../../core/db/database.dart';
import 'alarm_clock_channel.dart';
import 'reminder_settings.dart';

/// 复习提醒的调度（v3.13）。
///
/// ## 为什么从插件换成原生通道
///
/// v3.12 用 flutter_local_notifications 的 `zonedSchedule` +
/// `inexactAllowWhileIdle`。真机实测（vivo V2148A / Android 13）：
/// App 切到后台后，闹钟**从系统队列消失但通知没送达**——
/// dumpsys 里只剩 `alarm_cancelled`，logcat 没有 receiver 调用。
/// 前台时能送达，延迟 20 秒到近 2 分钟不等。
///
/// 根因是那个「非精确」：系统允许在 `window` 内任意时刻送达，
/// 而 ROM 的省电策略可以把它一直往后推。
///
/// 现在改用 `AlarmManager.setAlarmClock`（见 AlarmClockPlugin）：
/// 闹钟级调度，系统在状态栏显示「下一个闹钟」，Doze 与多数 ROM
/// 的省电策略对它让路。参考拾光课程表的做法。
///
/// ## 保留的业务判断
///
/// **只在「今天确实有到期卡」时才排**。无条件每天弹通知会把提醒变成噪音：
/// 用户休学两天就会关掉通知，之后再也不会开。所以每次排程前先查库，
/// 没卡就取消已有的闹钟。
///
/// 因此 [reschedule] 必须在这几个时机调用：
///   · 开启提醒 / 改时间
///   · App 启动（ReminderBootstrap）
///   · 复习完一批之后（到期卡可能清零）
class ReminderService {
  ReminderService(this._db, {AlarmClockChannel? channel})
    : _channel = channel ?? const AlarmClockChannel();

  final AppDatabase _db;
  final AlarmClockChannel _channel;

  /// 今天到期（含已逾期）的卡数。口径与卡库一致：
  /// 未删除、未挂起、due <= 现在。
  Future<int> dueTodayCount({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final rows = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM cards '
          'WHERE deleted_at IS NULL AND suspended = 0 AND due <= ?',
          variables: [Variable.withInt(at.toUtc().millisecondsSinceEpoch)],
          readsFrom: {_db.cards},
        )
        .get();
    return rows.first.read<int>('c');
  }

  /// 系统是否允许精确闹钟。Android 12+ 需要，拒绝时排不上。
  Future<bool> canScheduleExact() => _channel.canScheduleExact();

  /// 按当前设置重排提醒。返回**是否真的排上了**。
  ///
  /// 关闭 / 今天没卡 / 缺权限 → 取消已有闹钟并返回 false。
  /// 「没卡就取消」是闭环的关键：不然用户清空了队列，
  /// 晚上还会收到一条「今天有 0 张卡」的荒谬通知。
  Future<bool> reschedule(ReminderSettings settings, {DateTime? now}) async {
    await cancel();
    if (!settings.enabled) return false;

    final due = await dueTodayCount(now: now);
    if (due <= 0) return false;

    final at = settings.nextOccurrence(now ?? DateTime.now());
    final body = due == 1 ? '今天还有 1 张卡等你复习' : '今天还有 $due 张卡等你复习';
    try {
      return await _channel.schedule(at: at, title: '该复习了', body: body);
    } on Object {
      // 缺精确闹钟权限时原生层会抛，这里当作「没排上」交给 UI 提示。
      return false;
    }
  }

  Future<void> cancel() async {
    try {
      await _channel.cancel();
    } on Object {
      // 取消失败不该阻断流程（比如旧版本没这个通道）。
    }
  }

  /// 立刻发一条，供设置页「试一下」与真机验证。
  Future<void> notifyNow({required String title, required String body}) =>
      _channel.notifyNow(title: title, body: body);

  /// 仅供测试：拿不到真实平台实现时跳过调度，只走业务判断。
  static bool get isSupportedPlatform => Platform.isAndroid || Platform.isIOS;
}
