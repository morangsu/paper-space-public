import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 原生 Android EditText 输入框。
///
/// 在 Android release 构建中，普通文本字段走原生 EditText，以便触发华为全局手写；
/// 密码/密钥、数字、只读等字段自动回退到 Flutter TextField。
/// 主机测试和 iOS 也回退到 Flutter TextField。
class NativeTextField extends StatefulWidget {
  const NativeTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration,
    this.keyboardType,
    this.obscureText = false,
    this.readOnly = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.autofocus = false,
    this.enabled = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.inputFormatters,
    this.native = true,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final InputDecoration? decoration;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool readOnly;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final bool enabled;
  final TextStyle? style;
  final TextAlign textAlign;
  final List<TextInputFormatter>? inputFormatters;
  /// 密码/密钥等敏感字段显式设为 false，始终使用 Flutter TextField。
  final bool native;

  @override
  State<NativeTextField> createState() => _NativeTextFieldState();
}

const MethodChannel _nativeTextFieldChannel = MethodChannel(
  'paper_space/native_text_field',
);

/// 原生字段可能已被移除/重建；异步回传失败不应变成未处理异常。
Future<void> _invokeNative(String method, Map<String, Object?> args) async {
  try {
    await _nativeTextFieldChannel.invokeMethod<void>(method, args);
  } on MissingPluginException {
    // 回退路径/已销毁。
  } on PlatformException {
    // 原生 view 已不存在（例如快速切页）。
  }
}

final Map<int, _NativeTextFieldState> _nativeViews = {};
bool _nativeHandlerInstalled = false;

void _ensureNativeHandler() {
  if (_nativeHandlerInstalled) return;
  _nativeHandlerInstalled = true;
  _nativeTextFieldChannel.setMethodCallHandler((call) async {
    final args = call.arguments;
    if (args is! Map) return;
    final viewId = args['viewId'];
    if (viewId is! int) return;
    final state = _nativeViews[viewId];
    if (state == null) return;
    switch (call.method) {
      case 'textChanged':
        state._onNativeText(
          args['text'] as String? ?? '',
          args['selectionStart'] as int? ?? 0,
          args['selectionEnd'] as int? ?? 0,
        );
      case 'selectionChanged':
        state._onNativeSelection(
          args['selectionStart'] as int? ?? 0,
          args['selectionEnd'] as int? ?? 0,
        );
      case 'focusChanged':
        state._onNativeFocus(args['focused'] == true);
      case 'submitted':
        state._onNativeSubmitted();
    }
  });
}

class _NativeTextFieldState extends State<NativeTextField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _ownsController = false;
  bool _ownsFocusNode = false;
  int? _viewId;
  bool _suppressController = false;

  bool get _useNative {
    if (!Platform.isAndroid || !kReleaseMode) return false;
    if (!widget.native) return false;
    if (widget.obscureText || widget.readOnly || !widget.enabled) return false;
    if (widget.inputFormatters?.isNotEmpty == true) return false;
    final type = widget.keyboardType;
    if (type != null &&
        (type.index == TextInputType.number.index ||
            type.index == TextInputType.phone.index ||
            type.index == TextInputType.datetime.index ||
            type.index == TextInputType.visiblePassword.index)) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _ownsController = widget.controller == null;
    _focusNode = widget.focusNode ?? FocusNode();
    _ownsFocusNode = widget.focusNode == null;
    _controller.addListener(_onControllerChanged);
    _focusNode.addListener(_onFocusChanged);
    if (_useNative) _ensureNativeHandler();
  }

  @override
  void didUpdateWidget(covariant NativeTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      if (_ownsController) _controller.dispose();
      _controller = widget.controller ?? TextEditingController();
      _ownsController = widget.controller == null;
      _controller.addListener(_onControllerChanged);
      final viewId = _viewId;
      if (viewId != null) {
        final selection = _controller.selection;
        unawaited(_invokeNative('setText', {
          'viewId': viewId,
          'text': _controller.text,
          'selectionStart': selection.isValid
              ? selection.start
              : _controller.text.length,
          'selectionEnd': selection.isValid
              ? selection.end
              : _controller.text.length,
        }));
      }
    }
    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode?.removeListener(_onFocusChanged);
      if (_ownsFocusNode) _focusNode.dispose();
      _focusNode = widget.focusNode ?? FocusNode();
      _ownsFocusNode = widget.focusNode == null;
      _focusNode.addListener(_onFocusChanged);
    }
    final useNative = _useNative;
    if (!useNative && _viewId != null) {
      final viewId = _viewId!;
      _nativeViews.remove(viewId);
      unawaited(_invokeNative('dispose', {'viewId': viewId}));
      _viewId = null;
    } else if (useNative) {
      _ensureNativeHandler();
    }
  }

  @override
  void dispose() {
    final viewId = _viewId;
    if (viewId != null) {
      _nativeViews.remove(viewId);
      unawaited(_invokeNative('dispose', {'viewId': viewId}));
    }
    _controller.removeListener(_onControllerChanged);
    _focusNode.removeListener(_onFocusChanged);
    if (_ownsController) _controller.dispose();
    if (_ownsFocusNode) _focusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    if (_suppressController) return;
    final viewId = _viewId;
    if (viewId == null) return;
    final selection = _controller.selection;
    final start = selection.isValid ? selection.start : _controller.text.length;
    final end = selection.isValid ? selection.end : _controller.text.length;
    unawaited(_invokeNative('setText', {
      'viewId': viewId,
      'text': _controller.text,
      'selectionStart': start,
      'selectionEnd': end,
    }));
  }

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() {});
    final viewId = _viewId;
    if (viewId == null) return;
    unawaited(_invokeNative(
      _focusNode.hasFocus ? 'requestFocus' : 'clearFocus',
      {'viewId': viewId},
    ));
  }

  void _onNativeText(String text, int start, int end) {
    if (!mounted) return;
    final safeStart = start.clamp(0, text.length);
    final safeEnd = end.clamp(0, text.length);
    _suppressController = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: safeStart, extentOffset: safeEnd),
    );
    _suppressController = false;
    widget.onChanged?.call(text);
    setState(() {});
  }

  void _onNativeSelection(int start, int end) {
    if (!mounted) return;
    final text = _controller.text;
    _suppressController = true;
    _controller.selection = TextSelection(
      baseOffset: start.clamp(0, text.length),
      extentOffset: end.clamp(0, text.length),
    );
    _suppressController = false;
    setState(() {});
  }

  void _onNativeFocus(bool focused) {
    if (!mounted) return;
    if (focused && !_focusNode.hasFocus) {
      _focusNode.requestFocus();
    } else if (!focused && _focusNode.hasFocus) {
      _focusNode.unfocus();
    }
    setState(() {});
  }

  void _onNativeSubmitted() {
    widget.onSubmitted?.call(_controller.text);
  }

  void _onPlatformViewCreated(int id) {
    _viewId = id;
    _nativeViews[id] = this;
    if (widget.autofocus || _focusNode.hasFocus) {
      unawaited(_invokeNative('requestFocus', {'viewId': id}));
    }
  }

  String _inputTypeName() {
    final type = widget.keyboardType;
    if (type == null) return 'text';
    if (type == TextInputType.url) return 'url';
    if (type == TextInputType.emailAddress) return 'email';
    if (type == TextInputType.multiline || (widget.maxLines ?? 1) != 1) {
      return 'multiline';
    }
    return 'text';
  }

  String? _imeActionName() {
    final action = widget.textInputAction;
    if (action == null) return null;
    return switch (action) {
      TextInputAction.done => 'done',
      TextInputAction.search => 'search',
      TextInputAction.next => 'next',
      TextInputAction.go => 'go',
      TextInputAction.send => 'send',
      TextInputAction.newline => 'newline',
      _ => 'done',
    };
  }

  String _textAlignName() {
    return switch (widget.textAlign) {
      TextAlign.center => 'center',
      TextAlign.end => 'end',
      _ => 'start',
    };
  }

  double get _contentHeight {
    if (widget.maxLines == 1) return 28;
    if (widget.maxLines == null) return 160;
    final lines = (widget.minLines ?? widget.maxLines ?? 1).clamp(1, 8);
    return lines * 22.0 + 8;
  }

  @override
  Widget build(BuildContext context) {
    if (!_useNative) {
      return TextField(
        controller: _controller,
        focusNode: _focusNode,
        decoration: widget.decoration,
        keyboardType: widget.keyboardType,
        obscureText: widget.obscureText,
        readOnly: widget.readOnly,
        maxLines: widget.maxLines,
        minLines: widget.minLines,
        maxLength: widget.maxLength,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        textInputAction: widget.textInputAction,
        autofocus: widget.autofocus,
        enabled: widget.enabled,
        style: widget.style,
        textAlign: widget.textAlign,
        inputFormatters: widget.inputFormatters,
      );
    }

    final theme = Theme.of(context);
    final style = widget.style ?? theme.textTheme.bodyLarge;
    final decoration = widget.decoration ?? const InputDecoration();
    final textColor = style?.color?.toARGB32() ?? 0xFF000000;
    final hintColor = decoration.hintStyle?.color?.toARGB32() ?? 0xFF888888;
    final fontSize = style?.fontSize ?? 16.0;
    final nativeDecoration = decoration.copyWith(
      hintText: '',
      counterText: widget.maxLength != null
          ? '${_controller.text.length}/${widget.maxLength}'
          : decoration.counterText,
    );
    final multiline = (widget.maxLines ?? 1) != 1;
    final selection = _controller.selection;
    final creationParams = <String, dynamic>{
      'text': _controller.text,
      'hint': decoration.hintText,
      'multiline': multiline,
      'maxLines': widget.maxLines,
      'minLines': widget.minLines,
      'maxLength': widget.maxLength,
      'inputType': _inputTypeName(),
      'imeAction': _imeActionName(),
      'textColor': textColor,
      'hintColor': hintColor,
      'fontSize': fontSize,
      'textAlign': _textAlignName(),
      'enabled': widget.enabled,
      'selectionStart': selection.isValid ? selection.start : _controller.text.length,
      'selectionEnd': selection.isValid ? selection.end : _controller.text.length,
    };

    return InputDecorator(
      decoration: nativeDecoration,
      baseStyle: style,
      textAlign: widget.textAlign,
      isFocused: _focusNode.hasFocus,
      isEmpty: _controller.text.isEmpty,
      child: SizedBox(
        height: _contentHeight,
        child: AndroidView(
          viewType: 'paper_space/native_text_field',
          creationParams: creationParams,
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _onPlatformViewCreated,
        ),
      ),
    );
  }
}
