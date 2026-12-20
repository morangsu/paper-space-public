package io.github.morangsu.paperspace

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/**
 * v3.13：注册 `paper_space/alarm_clock` 通道。
 *
 * 为什么需要原生：Flutter 侧的通知插件只能走 `setExact*` 系列，
 * 而我们要的是 `setAlarmClock`（闹钟级，不被 Doze/省电策略延迟）。
 * 详见 AlarmClockPlugin 的注释。
 *
 * v3.21：注册 `paper_space/intents` 通道，处理系统分享/打开 JSON 题库与桌面长按快捷方式。
 */
class MainActivity : FlutterActivity() {
    private var intentChannel: MethodChannel? = null
    private var pendingIntentPayload: Map<String, Any?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AlarmClockPlugin.CHANNEL,
        ).setMethodCallHandler(AlarmClockPlugin(applicationContext))

        val nativeTextFieldChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NativeTextFieldViewFactory.CHANNEL,
        )
        nativeTextFieldChannel.setMethodCallHandler { call, result ->
            val viewId = call.argument<Int>("viewId")
            val view = viewId?.let { NativeTextFieldViewFactory.views[it] }
            if (view == null) {
                result.error("NO_VIEW", "Unknown native text field: $viewId", null)
                return@setMethodCallHandler
            }
            view.handle(call.method, call.arguments as? Map<*, *>)
            result.success(null)
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            NativeTextFieldViewFactory.VIEW_TYPE,
            NativeTextFieldViewFactory(nativeTextFieldChannel),
        )

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            INTENT_CHANNEL,
        )
        intentChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialIntent" -> {
                    val payload = pendingIntentPayload ?: parseIntent(intent)
                    pendingIntentPayload = null
                    result.success(payload)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = parseIntent(intent) ?: return
        val channel = intentChannel
        if (channel == null) {
            pendingIntentPayload = payload
        } else {
            channel.invokeMethod("intent", payload)
        }
    }

    private fun parseIntent(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        when (intent.action) {
            ACTION_OPEN_PRACTICE ->
                return mapOf("kind" to "shortcut", "target" to "practice")
            ACTION_RESUME_PRACTICE ->
                return mapOf("kind" to "shortcut", "target" to "practice_resume")
            Intent.ACTION_SEND -> {
                val stream = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
                }
                if (stream != null) {
                    readUriToCache(stream)?.let { return it }
                }
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)
                if (!text.isNullOrBlank()) {
                    return mapOf("kind" to "share_text", "text" to text)
                }
                return null
            }
            Intent.ACTION_VIEW -> return readUriToCache(intent.data)
        }
        return null
    }

    private fun readUriToCache(uri: Uri?): Map<String, Any?>? {
        if (uri == null) return null
        return try {
            val dir = File(cacheDir, "shared_imports").apply { mkdirs() }
            val file = File(dir, "shared_${System.currentTimeMillis()}.json")
            val input = contentResolver.openInputStream(uri)
                ?: return mapOf("kind" to "share_error", "message" to "无法读取分享的文件")
            var tooLarge = false
            input.use { src ->
                FileOutputStream(file).use { dst ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val read = src.read(buffer)
                        if (read <= 0) break
                        total += read
                        if (total > MAX_SHARED_BYTES) {
                            tooLarge = true
                            break
                        }
                        dst.write(buffer, 0, read)
                    }
                }
            }
            if (tooLarge) {
                file.delete()
                mapOf("kind" to "share_error", "message" to "文件超过 16MB，无法作为题库导入")
            } else {
                mapOf(
                    "kind" to "share_file",
                    "path" to file.absolutePath,
                    "name" to displayName(uri),
                )
            }
        } catch (e: Exception) {
            mapOf(
                "kind" to "share_error",
                "message" to (e.message ?: "读取分享文件失败"),
            )
        }
    }

    private fun displayName(uri: Uri): String? {
        val queried = try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
        return queried ?: uri.lastPathSegment
    }

    companion object {
        private const val INTENT_CHANNEL = "paper_space/intents"
        private const val ACTION_OPEN_PRACTICE =
            "io.github.morangsu.paperspace.action.OPEN_PRACTICE"
        private const val ACTION_RESUME_PRACTICE =
            "io.github.morangsu.paperspace.action.RESUME_PRACTICE"
        private const val MAX_SHARED_BYTES = 16L * 1024 * 1024
    }
}
