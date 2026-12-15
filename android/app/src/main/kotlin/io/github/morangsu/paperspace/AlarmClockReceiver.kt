package io.github.morangsu.paperspace

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 复习提醒的闹钟接收器（v3.13）。
 *
 * 只用 `setAlarmClock` 的闹钟会走到这里，然后直接发通知。
 * 不做任何异步查询：闹钟触发时 App 进程可能刚被拉起，
 * 读库会拖慢送达，而且正文在排程时就已经算好了。
 */
class AlarmClockReceiver : BroadcastReceiver() {

    companion object {
        const val ACTION_REVIEW_REMINDER = "io.github.morangsu.paperspace.REVIEW_REMINDER"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
    }

    override fun onReceive(context: Context?, intent: Intent?) {
        val ctx = context ?: return
        val act = intent?.action ?: return
        if (act != ACTION_REVIEW_REMINDER) return

        val title = intent.getStringExtra(EXTRA_TITLE) ?: "该复习了"
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        try {
            AlarmClockPlugin(ctx).showNotification(title, body)
        } catch (e: Throwable) {
            android.util.Log.e("AlarmClockReceiver", "showNotification failed", e)
        }
    }
}
