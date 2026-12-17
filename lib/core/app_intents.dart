import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 根 Messenger：原生分享失败等无页面上下文的提示用。
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// 原生层（Android）转发过来的外部意图：分享/打开题库 JSON 或桌面快捷方式。
class AppIntentPayload {
  const AppIntentPayload({
    required this.kind,
    this.path,
    this.text,
    this.name,
    this.target,
    this.message,
  });

  /// shortcut / share_file / share_text / share_error。
  final String kind;
  final String? path;
  final String? text;
  final String? name;

  /// 快捷方式目标：practice / practice_resume。
  final String? target;
  final String? message;

  static AppIntentPayload? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final kind = '${raw['kind'] ?? ''}'.trim();
    if (kind.isEmpty) return null;
    String? str(Object? value) {
      final text = value == null ? '' : '$value';
      return text.isEmpty ? null : text;
    }

    return AppIntentPayload(
      kind: kind,
      path: str(raw['path']),
      text: str(raw['text']),
      name: str(raw['name']),
      target: str(raw['target']),
      message: str(raw['message']),
    );
  }
}

/// `paper_space/intents` 通道的 Dart 侧封装。
class AppIntents {
  static const MethodChannel _channel = MethodChannel('paper_space/intents');

  /// 冷启动时的初始意图；没有原生插件（单元测试/桌面）返回 null。
  static Future<AppIntentPayload?> readInitial() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('getInitialIntent');
      return AppIntentPayload.fromMap(raw);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 应用已在运行时，原生 `onNewIntent` 通过 `intent` 方法转发过来。
  static void setHandler(Future<void> Function(AppIntentPayload) onPayload) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'intent') return null;
      final payload = AppIntentPayload.fromMap(call.arguments);
      if (payload != null) await onPayload(payload);
      return null;
    });
  }
}
