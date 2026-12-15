package io.github.morangsu.paperspace

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * v3.13：注册 `paper_space/alarm_clock` 通道。
 *
 * 为什么需要原生：Flutter 侧的通知插件只能走 `setExact*` 系列，
 * 而我们要的是 `setAlarmClock`（闹钟级，不被 Doze/省电策略延迟）。
 * 详见 AlarmClockPlugin 的注释。
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AlarmClockPlugin.CHANNEL,
        ).setMethodCallHandler(AlarmClockPlugin(applicationContext))
    }
}
