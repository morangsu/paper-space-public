package io.github.morangsu.paperspace

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 复习提醒的原生排程（v3.13）。
 *
 * ## 为什么不用 flutter_local_notifications 的 zonedSchedule
 *
 * 它最终走 `AlarmManager.setExactAndAllowWhileIdle`（或非精确变体）。
 * 真机实测（vivo V2148A / Android 13）：非精确模式下，App 切到后台后
 * 闹钟被消耗但 receiver 没被调用，通知**根本没送达**——系统省电策略
 * 直接把它吞了。
 *
 * ## 为什么用 `setAlarmClock`
 *
 * `AlarmManager.setAlarmClock` 是**闹钟级**调度，与普通精确闹钟不同：
 *   · 系统在状态栏显示「下一个闹钟」，等于对用户做了承诺
 *   · Doze / 打盹不会延迟它
 *   · 多数 ROM 的省电白名单对闹钟级让路（这正是要的）
 *
 * 参考：拾光课程表（ShiGuangSchedule）也是这么做的。
 *
 * ## 代价
 *
 * `setAlarmClock` 在 Android 12+ 仍需 `canScheduleExactAlarms()`。
 * 但系统把它当「用户可见的闹钟」，多数机器默认放行；不放行时本类会
 * 返回明确错误交给 Dart 层提示，而不是静默失败。
 */
class AlarmClockPlugin(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "paper_space/alarm_clock"

        /** 与 Dart 侧的渠道 id 保持一致。 */
        private const val NOTIFICATION_CHANNEL_ID = "review_reminder_v2"
        private const val NOTIFICATION_CHANNEL_NAME = "复习提醒"
        private const val NOTIFICATION_CHANNEL_DESC = "到了你设定的时间，提醒今天还有多少张卡要复习"

        private const val REQUEST_CODE = 1001
        private const val NOTIFICATION_ID = 1001

        // v3.19（P1-2）：重启后系统会清空所有闹钟。setAlarmClock 走的是本插件，
        // 没有注册给 flutter_local_notifications 的那个 boot receiver，
        // 所以把「下一次闹钟」的排程信息持久化，由 AlarmClockBootReceiver 重排。
        private const val PREFS = "alarm_clock"
        private const val KEY_AT = "atMillis"
        private const val KEY_HOUR = "hour"
        private const val KEY_MINUTE = "minute"
        private const val KEY_TITLE = "title"
        private const val KEY_BODY = "body"

        internal fun savePending(context: Context, atMillis: Long, title: String, body: String) {
            val cal = Calendar.getInstance().apply { timeInMillis = atMillis }
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putLong(KEY_AT, atMillis)
                .putInt(KEY_HOUR, cal.get(Calendar.HOUR_OF_DAY))
                .putInt(KEY_MINUTE, cal.get(Calendar.MINUTE))
                .putString(KEY_TITLE, title)
                .putString(KEY_BODY, body)
                .apply()
        }

        internal fun clearPending(context: Context) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply()
        }

        /** 已保存的每日提醒时刻（本地时区的 hour/minute）与文案。 */
        internal data class PendingAlarm(
            val hour: Int,
            val minute: Int,
            val title: String,
            val body: String,
        )

        internal fun readPending(context: Context): PendingAlarm? {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val at = p.getLong(KEY_AT, 0L)
            if (at <= 0L) return null
            return PendingAlarm(
                hour = p.getInt(KEY_HOUR, -1),
                minute = p.getInt(KEY_MINUTE, -1),
                title = p.getString(KEY_TITLE, "") ?: "",
                body = p.getString(KEY_BODY, "") ?: "",
            ).takeIf { it.hour in 0..23 && it.minute in 0..59 }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "schedule" -> {
                    val atMillis = call.argument<Number>("atMillis")?.toLong()
                    val title = call.argument<String>("title") ?: "该复习了"
                    val body = call.argument<String>("body") ?: ""
                    if (atMillis == null) {
                        result.error("bad_args", "缺少 atMillis", null)
                        return
                    }
                    schedule(atMillis, title, body)
                    result.success(canScheduleExact())
                }

                "cancel" -> {
                    cancel()
                    result.success(null)
                }

                "canScheduleExact" -> result.success(canScheduleExact())

                // 立刻发一条，供设置页的「试一下」与真机验证用。
                "notifyNow" -> {
                    val title = call.argument<String>("title") ?: "该复习了"
                    val body = call.argument<String>("body") ?: ""
                    showNotification(title, body)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("alarm_error", e.message ?: e.toString(), null)
        }
    }

    private fun alarmManager(): AlarmManager? =
        context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

    private fun canScheduleExact(): Boolean {
        val am = alarmManager() ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }
    }

    private fun pendingIntent(title: String, body: String): PendingIntent {
        val intent = Intent(context, AlarmClockReceiver::class.java).apply {
            action = AlarmClockReceiver.ACTION_REVIEW_REMINDER
            putExtra(AlarmClockReceiver.EXTRA_TITLE, title)
            putExtra(AlarmClockReceiver.EXTRA_BODY, body)
        }
        return PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /**
     * 排一个闹钟级闹钟。
     *
     * 每天同一时刻的重复不靠系统 interval（setAlarmClock 不支持重复），
     * 而是由 App 每次启动 / 每次改设置时重排下一次——与 v3.12 的语义一致，
     * 也避免了「重复闹钟在跨天后文案变旧」的问题。
     */
    internal fun schedule(atMillis: Long, title: String, body: String) {
        cancel()
        val am = alarmManager() ?: throw IllegalStateException("AlarmManager 不可用")

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            // 不排一个不准的闹钟来假装成功——调用方要能看到 false 并提示用户。
            throw IllegalStateException("缺少精确闹钟权限")
        }

        val showIntent = PendingIntent.getActivity(
            context,
            0,
            context.packageManager.getLaunchIntentForPackage(context.packageName),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val info = AlarmManager.AlarmClockInfo(atMillis, showIntent)
        am.setAlarmClock(info, pendingIntent(title, body))
        savePending(context, atMillis, title, body)
    }

    private fun cancel() {
        val am = alarmManager() ?: return
        val pi = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            Intent(context, AlarmClockReceiver::class.java).apply {
                action = AlarmClockReceiver.ACTION_REVIEW_REMINDER
            },
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        pi?.let {
            am.cancel(it)
            it.cancel()
        }
        clearPending(context)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(NOTIFICATION_ID)
    }

    private fun ensureChannel(nm: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (nm.getNotificationChannel(NOTIFICATION_CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            NOTIFICATION_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = NOTIFICATION_CHANNEL_DESC
            enableVibration(true)
        }
        nm.createNotificationChannel(channel)
    }

    internal fun showNotification(title: String, body: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        ensureChannel(nm)

        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val contentIntent = PendingIntent.getActivity(
            context,
            0,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(context, NOTIFICATION_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(context)
        }

        val notification = builder
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(android.app.Notification.BigTextStyle().bigText(body))
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .build()

        nm.notify(NOTIFICATION_ID, notification)
    }
}
