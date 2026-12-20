package io.github.morangsu.paperspace

import android.content.Context
import android.graphics.Color
import android.text.Editable
import android.text.InputFilter
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.ConcurrentHashMap

/**
 * 原生 Android EditText，用于在 Flutter 输入框里启用华为全局手写。
 * 普通文本字段使用；密码、数字、只读等由 Dart 侧回退到 Flutter TextField。
 */
class NativeTextFieldViewFactory(private val channel: MethodChannel) :
    PlatformViewFactory(StandardMessageCodec()) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = NativeTextFieldView(
            context,
            viewId,
            channel,
            args as? Map<*, *> ?: emptyMap<String, Any?>(),
        )
        views[viewId] = view
        return view
    }

    companion object {
        const val CHANNEL = "paper_space/native_text_field"
        const val VIEW_TYPE = "paper_space/native_text_field"
        val views = ConcurrentHashMap<Int, NativeTextFieldView>()
    }
}

private class SelectionEditText(context: Context) : EditText(context) {
    var onSelectionChangedListener: ((Int, Int) -> Unit)? = null

    override fun onSelectionChanged(selStart: Int, selEnd: Int) {
        super.onSelectionChanged(selStart, selEnd)
        onSelectionChangedListener?.invoke(selStart, selEnd)
    }
}

class NativeTextFieldView(
    context: Context,
    private val viewId: Int,
    private val channel: MethodChannel,
    args: Map<*, *>,
) : PlatformView {
    private val editText = SelectionEditText(context)
    private val container = FrameLayout(context)
    private var suppress = false

    init {
        editText.background = null
        editText.setPadding(0, 0, 0, 0)
        editText.setTextColor((args["textColor"] as? Number)?.toInt() ?: Color.BLACK)
        editText.setHintTextColor((args["hintColor"] as? Number)?.toInt() ?: Color.GRAY)
        editText.textSize = (args["fontSize"] as? Number)?.toFloat() ?: 16f

        val multiline = args["multiline"] as? Boolean ?: false
        val maxLines = (args["maxLines"] as? Number)?.toInt()
        val minLines = (args["minLines"] as? Number)?.toInt()
        val inputType = args["inputType"] as? String ?: "text"

        if (multiline) {
            editText.setSingleLine(false)
            editText.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            if (minLines != null) editText.minLines = minLines
            editText.maxLines = maxLines ?: 10000
            editText.gravity = Gravity.START or Gravity.TOP
        } else {
            editText.setSingleLine(true)
            editText.inputType = InputType.TYPE_CLASS_TEXT
            editText.gravity = Gravity.START or Gravity.CENTER_VERTICAL
        }
        when (inputType) {
            "url" -> editText.inputType =
                InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            "email" -> editText.inputType =
                InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS
        }
        if (multiline && (inputType == "text" || inputType == "multiline")) {
            editText.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
        }

        val textAlign = args["textAlign"] as? String ?: "start"
        val vertical = if (multiline) Gravity.TOP else Gravity.CENTER_VERTICAL
        editText.gravity = when (textAlign) {
            "center" -> Gravity.CENTER_HORIZONTAL or vertical
            "end" -> Gravity.END or vertical
            else -> Gravity.START or vertical
        }

        val imeAction = args["imeAction"] as? String
        editText.imeOptions = when (imeAction) {
            "search" -> EditorInfo.IME_ACTION_SEARCH
            "next" -> EditorInfo.IME_ACTION_NEXT
            "go" -> EditorInfo.IME_ACTION_GO
            "send" -> EditorInfo.IME_ACTION_SEND
            "done" -> EditorInfo.IME_ACTION_DONE
            "newline" -> EditorInfo.IME_ACTION_NONE
            else -> if (multiline) EditorInfo.IME_ACTION_NONE else EditorInfo.IME_ACTION_DONE
        }

        val maxLength = (args["maxLength"] as? Number)?.toInt()
        if (maxLength != null && maxLength > 0) {
            editText.filters = arrayOf<InputFilter>(InputFilter.LengthFilter(maxLength))
        }
        editText.hint = args["hint"] as? String
        editText.isEnabled = args["enabled"] as? Boolean ?: true

        val initialText = args["text"] as? String ?: ""
        if (initialText.isNotEmpty()) {
            suppress = true
            editText.setText(initialText)
            suppress = false
        }
        val selectionStart = (args["selectionStart"] as? Number)?.toInt()
        val selectionEnd = (args["selectionEnd"] as? Number)?.toInt()
        if (selectionStart != null && selectionEnd != null) {
            val start = selectionStart.coerceIn(0, editText.text.length)
            val end = selectionEnd.coerceIn(0, editText.text.length)
            editText.setSelection(start, end)
        }

        editText.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                if (suppress) return
                send(
                    "textChanged",
                    mapOf(
                        "text" to (s?.toString() ?: ""),
                        "selectionStart" to editText.selectionStart,
                        "selectionEnd" to editText.selectionEnd,
                    ),
                )
            }
        })
        editText.onSelectionChangedListener = { start, end ->
            if (!suppress) {
                send(
                    "selectionChanged",
                    mapOf("selectionStart" to start, "selectionEnd" to end),
                )
            }
        }
        editText.setOnFocusChangeListener { _, hasFocus ->
            send("focusChanged", mapOf("focused" to hasFocus))
        }
        editText.setOnEditorActionListener { _, actionId, event ->
            if (event != null) return@setOnEditorActionListener false
            if (actionId == EditorInfo.IME_ACTION_NONE) return@setOnEditorActionListener false
            send("submitted", emptyMap<String, Any?>())
            true
        }

        container.addView(
            editText,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
    }

    private fun send(method: String, args: Map<String, Any?>) {
        val payload = HashMap<String, Any?>(args)
        payload["viewId"] = viewId
        channel.invokeMethod(method, payload)
    }

    fun handle(method: String, args: Map<*, *>?) {
        when (method) {
            "setText" -> {
                val text = args?.get("text") as? String ?: ""
                if (editText.text.toString() != text) {
                    suppress = true
                    editText.setText(text)
                    suppress = false
                }
                val start = ((args?.get("selectionStart") as? Number)?.toInt() ?: editText.selectionStart)
                    .coerceIn(0, editText.text.length)
                val end = ((args?.get("selectionEnd") as? Number)?.toInt() ?: editText.selectionEnd)
                    .coerceIn(0, editText.text.length)
                editText.setSelection(start, end)
            }
            "requestFocus" -> {
                editText.requestFocus()
                editText.post { editText.requestFocus() }
            }
            "clearFocus" -> editText.clearFocus()
            "setEnabled" -> {
                editText.isEnabled = args?.get("enabled") as? Boolean ?: true
            }
            "dispose" -> Unit
        }
    }

    override fun getView(): View = container

    override fun dispose() {
        NativeTextFieldViewFactory.views.remove(viewId)
    }
}