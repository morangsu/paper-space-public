package io.github.morangsu.paperspace

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar

/**
 * v3.19（P1-2）：系统重启/App 更新后把 `setAlarmClock` 的每日提醒重新挂上。
 *
 * 为什么需要：系统重启会清空所有 AlarmManager 闹钟；`setAlarmClock` 走的是
 * 本项目自己的 AlarmClockPlugin，而 flutter_local_notifications 的
 * ScheduledNotificationBootReceiver 只认识插件自己的 zonedSchedule 闹钟，
 * 管不到这里。所以 AlarmClockPlugin 排程时把「下一次时刻」持久化到
 * SharedPreferences，本 receiver 在 BOOT_COMPLETED / MY_PACKAGE_REPLACED
 * 时读出来，按「今天还没到就今天、已经过了就明天」重排。
 *
 * 只重排系统允许精确闹钟的情况；`canScheduleExactAlarms()` 为 false 时
 * 安静跳过，等用户打开 App 再提示，不在通知栏里弹报错。
 */
class AlarmClockBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        val ctx = context ?: return
        val action = intent?.action ?: return
        android.util.Log.i("AlarmClockBootReceiver", "onReceive action=$action")
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED &&
            action != "android.intent.action.QUICKBOOT_POWERON"
        ) return

        val pending = AlarmClockPlugin.readPending(ctx) ?: return
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as? android.app.AlarmManager
                ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
                return
            }
            val now = Calendar.getInstance()
            val at = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, pending.hour)
                set(Calendar.MINUTE, pending.minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            // 严格晚于当前时刻：正好相等也算过期，排到明天。
            if (at.timeInMillis <= now.timeInMillis) {
                at.add(Calendar.DAY_OF_YEAR, 1)
            }
            AlarmClockPlugin(ctx).schedule(at.timeInMillis, pending.title, pending.body)
        } catch (e: Throwable) {
            android.util.Log.e("AlarmClockBootReceiver", "reschedule failed", e)
        }
    }
}
