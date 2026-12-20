import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_context.dart';

bool _isLoopbackAiHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[') && h.endsWith(']')) {
    h = h.substring(1, h.length - 1);
  }
  if (h == 'localhost' || h == '::1') return true;
  final parts = h.split('.');
  if (parts.length != 4) return false;
  for (final part in parts) {
    if (part.isEmpty || !RegExp(r'^\d{1,3}$').hasMatch(part)) return false;
    final n = int.parse(part);
    if (n < 0 || n > 255) return false;
  }
  return parts[0] == '127';
}

/// 校验 AI Base URL：必须 HTTPS；仅本机回环地址允许 http，便于本地测试。
/// 拒绝把 API Key 通过明文 HTTP 或非法 URL 发出去。
String? aiBaseUrlValidationError(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return 'Base URL 不能为空';
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return 'Base URL 格式不对';
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    return 'Base URL 要以 https:// 开头';
  }
  if (scheme == 'http' && !_isLoopbackAiHost(uri.host)) {
    return 'Base URL 需要 HTTPS（明文 HTTP 会暴露 API Key）';
  }
  if (uri.userInfo.isNotEmpty) {
    return 'Base URL 不要包含账号密码';
  }
  return null;
}

/// 云端调用失败的可展示错误。
class AiClientError implements Exception {
  const AiClientError(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// 一次请求的输入：已按预算裁剪好的上下文。
class AiChatRequest {
  const AiChatRequest({
    required this.plan,
    required this.userMessage,
    required this.model,
    this.temperature = 0.7,
    this.reasoningEffort,
  });

  final AiContextPlan plan;
  final String userMessage;
  final String model;
  final double temperature;

  /// 可选的 reasoning_effort（low / medium / high）；null 或空 = 不传，使用服务端默认。
  final String? reasoningEffort;

  /// 组装成 OpenAI 兼容的 messages 数组。
  ///
  /// 顺序固定：system（提示词 + 记忆 + 召回卡片）→ 保留的历史 → 本次用户消息。
  List<Map<String, String>> toMessages() {
    final system = StringBuffer();
    if (plan.prompt.trim().isNotEmpty) {
      system.writeln(plan.prompt.trim());
    }
    if (plan.memories.trim().isNotEmpty) {
      system.writeln();
      system.writeln('【记忆】');
      system.writeln(plan.memories.trim());
    }
    if (plan.recalledCards.isNotEmpty) {
      system.writeln();
      system.writeln('【相关卡片】');
      for (final card in plan.recalledCards) {
        system.writeln('- $card');
      }
    }
    final messages = <Map<String, String>>[];
    if (system.isNotEmpty) {
      messages.add({'role': 'system', 'content': system.toString().trim()});
    }
    for (final m in plan.history) {
      messages.add({'role': m.role.wire, 'content': m.content});
    }
    messages.add({'role': 'user', 'content': userMessage});
    return messages;
  }
}

/// 用户主动停止（与网络失败区分开：停止不该显示成错误）。
class AiClientCancelled implements Exception {
  const AiClientCancelled();

  @override
  String toString() => '已停止';
}

/// 云端 AI 客户端抽象（测试可替换）。
abstract interface class AiClient {
  /// 发起一次对话，返回助手回复全文。
  Future<String> complete(AiChatRequest request, {required String apiKey});

  /// 中断进行中的请求；正常结束时调用应无副作用。
  void cancel();
}

/// OpenAI 兼容实现（/chat/completions）。
///
/// 只用 http，不引入额外 SDK；密钥只放进请求头，**不写进任何日志或异常信息**。
class OpenAiCompatibleClient implements AiClient {
  OpenAiCompatibleClient({
    required this.baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 60),
  }) : _http = httpClient ?? http.Client();

  /// 形如 https://api.deepseek.com/v1
  final String baseUrl;
  final Duration timeout;
  final http.Client _http;

  /// 用户是否按了「停止」：用来把异常翻译成 [AiClientCancelled]。
  bool _cancelled = false;

  /// 当前进行中的请求的取消信号。
  ///
  /// 不用 `http.Client.close()` 来做取消：它对自定义 BaseClient 无效，
  /// 且会永久废掉这个 client，后续请求都得重建。改成「与取消信号竞速」，
  /// 这样取消是即时的，也不影响 client 复用。
  Completer<void>? _cancelSignal;

  @override
  void cancel() {
    _cancelled = true;
    final signal = _cancelSignal;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  @override
  Future<String> complete(
    AiChatRequest request, {
    required String apiKey,
  }) async {
    final baseError = aiBaseUrlValidationError(baseUrl);
    if (baseError != null) throw AiClientError(baseError);
    final uri = _endpoint();
    final payload = <String, dynamic>{
      'model': request.model,
      'messages': request.toMessages(),
      'temperature': request.temperature,
      'stream': false,
    };
    final effort = request.reasoningEffort?.trim() ?? '';
    if (effort.isNotEmpty) {
      payload['reasoning_effort'] = effort;
    }
    final body = jsonEncode(payload);

    // 每次请求一个新信号；取消时立即返回，不等网络。
    final signal = _cancelSignal = Completer<void>();
    _cancelled = false;

    late final http.Response response;
    try {
      final pending = _http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: body,
          )
          .timeout(timeout);
      // 与取消信号竞速：谁先完成用谁。取消时立刻返回，不等网络。
      // 用 Object? 承载两种结果：Response 或 null（取消）。
      final raced = await Future.any<Object?>([
        pending,
        signal.future.then<Object?>((_) => null),
      ]);
      if (raced is! http.Response) throw const AiClientCancelled();
      response = raced;
    } on AiClientCancelled {
      rethrow;
    } on TimeoutException {
      if (_cancelled) throw const AiClientCancelled();
      throw const AiClientError('请求超时：网络太慢或服务没响应，稍后重试');
    } catch (e) {
      if (_cancelled) throw const AiClientCancelled();
      // 只报异常类型，绝不把请求体（可能含笔记正文）或密钥放进错误里。
      throw AiClientError('网络请求失败（${e.runtimeType}）');
    } finally {
      _cancelSignal = null;
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw AiClientError(
        '密钥无效或权限不足（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode == 429) {
      throw const AiClientError('请求太频繁或额度用完（HTTP 429）', statusCode: 429);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiClientError(
        '服务返回错误（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    Map<String, dynamic> json;
    try {
      json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      throw const AiClientError('返回内容不是合法 JSON');
    }

    final choices = json['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiClientError('返回里没有 choices');
    }
    final first = choices.first;
    final message = first is Map ? first['message'] : null;
    final text = message is Map ? message['content'] : null;
    if (text is! String || text.trim().isEmpty) {
      throw const AiClientError('返回里没有正文');
    }
    return text.trim();
  }

  Uri _endpoint() {
    var base = baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    // 允许用户直接填到 /chat/completions，也允许只填到 /v1。
    if (base.endsWith('/chat/completions')) return Uri.parse(base);
    return Uri.parse('$base/chat/completions');
  }
}

/// 未配置云端时的占位客户端：明确抛错，让 UI 显示「去设置配置」。
class DisabledAiClient implements AiClient {
  const DisabledAiClient();

  @override
  Future<String> complete(
    AiChatRequest request, {
    required String apiKey,
  }) async {
    throw const AiClientError('还没开云端 AI：去 设置 · AI 配置');
  }

  @override
  void cancel() {}
}
