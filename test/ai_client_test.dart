import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paper_space/features/ai/ai_client.dart';
import 'package:paper_space/features/ai/ai_context.dart';
import 'package:paper_space/features/ai/ai_repository.dart';

AiMessage _msg(int id, String content, AiRole role) => AiMessage(
  id: id,
  sessionId: 1,
  role: role,
  content: content,
  citedCardIds: const [],
  trimmed: false,
  createdAt: DateTime(2026, 1, 1).add(Duration(minutes: id)),
);

AiContextPlan _plan({
  String prompt = '',
  String memories = '',
  List<String> cards = const [],
  List<AiMessage> history = const [],
}) => AiContextPlan(
  prompt: prompt,
  memories: memories,
  recalledCards: cards,
  history: history,
  trimmedMessageIds: const [],
  totalTokens: 0,
);

void main() {
  group('AiChatRequest.toMessages', () {
    test('空上下文只有一条 user', () {
      final req = AiChatRequest(plan: _plan(), userMessage: '你好', model: 'x');
      final msgs = req.toMessages();
      expect(msgs.length, 1);
      expect(msgs.single['role'], 'user');
      expect(msgs.single['content'], '你好');
    });

    test('提示词/记忆/召回卡片都进 system，且顺序为 提示词→记忆→卡片', () {
      final req = AiChatRequest(
        plan: _plan(prompt: '你是助教', memories: '目标：考 N2', cards: ['A：B']),
        userMessage: '解释一下',
        model: 'x',
      );
      final system = req.toMessages().first;
      expect(system['role'], 'system');
      final text = system['content']!;
      expect(text.indexOf('你是助教'), lessThan(text.indexOf('【记忆】')));
      expect(text.indexOf('【记忆】'), lessThan(text.indexOf('【相关卡片】')));
    });

    test('历史在 user 之前，且保持原顺序', () {
      final req = AiChatRequest(
        plan: _plan(
          history: [
            _msg(1, '第一问', AiRole.user),
            _msg(2, '第一答', AiRole.assistant),
          ],
        ),
        userMessage: '第二问',
        model: 'x',
      );
      final msgs = req.toMessages();
      expect(msgs.map((m) => m['role']), ['user', 'assistant', 'user']);
      expect(msgs.last['content'], '第二问');
    });
  });

  group('OpenAiCompatibleClient', () {
    test('成功时返回正文并带上 Bearer 头', () async {
      String? seenAuth;
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        httpClient: MockClient((request) async {
          seenAuth = request.headers['Authorization'];
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': ' 回答内容 '},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final text = await client.complete(
        AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
        apiKey: 'sk-test',
      );
      expect(text, '回答内容');
      expect(seenAuth, 'Bearer sk-test');
    });

    test('baseUrl 已含 /chat/completions 时不再拼一次', () async {
      late Uri seen;
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1/chat/completions',
        httpClient: MockClient((request) async {
          seen = request.url;
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'ok'},
                },
              ],
            }),
            200,
          );
        }),
      );
      await client.complete(
        AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
        apiKey: 'k',
      );
      expect(seen.path, '/v1/chat/completions');
    });

    test('拒绝非本机 http Base URL，不发出携带 Key 的请求', () async {
      var requested = false;
      final client = OpenAiCompatibleClient(
        baseUrl: 'http://api.example.com/v1',
        httpClient: MockClient((request) async {
          requested = true;
          return http.Response('', 200);
        }),
      );
      await expectLater(
        client.complete(
          AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
          apiKey: 'sk-secret',
        ),
        throwsA(
          isA<AiClientError>().having(
            (e) => e.message,
            'message',
            contains('HTTPS'),
          ),
        ),
      );
      expect(requested, isFalse);
    });

    test('Base URL 校验：https 与回环 http 允许，其它 http/账号密码拒绝', () {
      expect(aiBaseUrlValidationError('https://api.example.com/v1'), isNull);
      expect(aiBaseUrlValidationError('http://127.0.0.1:9/v1'), isNull);
      expect(aiBaseUrlValidationError('http://api.example.com/v1'), isNotNull);
      expect(
        aiBaseUrlValidationError('http://127.0.0.1.evil.example/v1'),
        isNotNull,
      );
      expect(aiBaseUrlValidationError('ftp://api.example.com/v1'), isNotNull);
      expect(
        aiBaseUrlValidationError('https://user:pass@api.example.com/v1'),
        isNotNull,
      );
      expect(aiBaseUrlValidationError(''), isNotNull);
    });

    test('末尾多余斜杠会被去掉', () async {
      late Uri seen;
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1///',
        httpClient: MockClient((request) async {
          seen = request.url;
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'ok'},
                },
              ],
            }),
            200,
          );
        }),
      );
      await client.complete(
        AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
        apiKey: 'k',
      );
      expect(seen.path, '/v1/chat/completions');
    });

    test('401 报密钥无效', () async {
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        httpClient: MockClient((_) async => http.Response('nope', 401)),
      );
      expect(
        () => client.complete(
          AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
          apiKey: 'bad',
        ),
        throwsA(
          isA<AiClientError>().having(
            (e) => e.message,
            'message',
            contains('密钥无效'),
          ),
        ),
      );
    });

    test('429 报额度/频率', () async {
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        httpClient: MockClient((_) async => http.Response('slow down', 429)),
      );
      expect(
        () => client.complete(
          AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
          apiKey: 'k',
        ),
        throwsA(
          isA<AiClientError>().having(
            (e) => e.message,
            'message',
            contains('429'),
          ),
        ),
      );
    });

    test('错误信息里不含密钥', () async {
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        httpClient: MockClient((_) async => http.Response('x', 500)),
      );
      try {
        await client.complete(
          AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
          apiKey: 'sk-super-secret',
        );
        fail('应当抛错');
      } on AiClientError catch (e) {
        expect(e.message, isNot(contains('sk-super-secret')));
      }
    });

    test('choices 为空时报错', () async {
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://api.example.com/v1',
        httpClient: MockClient(
          (_) async => http.Response(jsonEncode({'choices': []}), 200),
        ),
      );
      expect(
        () => client.complete(
          AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
          apiKey: 'k',
        ),
        throwsA(isA<AiClientError>()),
      );
    });
  });

  group('DisabledAiClient', () {
    test('未配置时给出明确指引', () async {
      expect(
        () => const DisabledAiClient().complete(
          AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
          apiKey: '',
        ),
        throwsA(
          isA<AiClientError>().having(
            (e) => e.message,
            'message',
            contains('设置 · AI'),
          ),
        ),
      );
    });
  });
  group('停止（cancel）', () {
    test('cancel 把进行中的请求转成 AiClientCancelled，而不是报错', () async {
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://example.com/v1',
        httpClient: _HangingClient(),
      );
      final future = client.complete(
        AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
        apiKey: 'k',
      );
      client.cancel();
      await expectLater(future, throwsA(isA<AiClientCancelled>()));
    });

    test('正常结束后 cancel 不影响已拿到的结果', () async {
      final client = OpenAiCompatibleClient(
        baseUrl: 'https://example.com/v1',
        httpClient: _OkClient(),
      );
      final reply = await client.complete(
        AiChatRequest(plan: _plan(), userMessage: 'q', model: 'm'),
        apiKey: 'k',
      );
      client.cancel();
      expect(reply, 'ok');
    });
  });
}

/// 永远挂起的 client：模拟网络慢时用户按「停止」。
class _HangingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return Completer<http.StreamedResponse>().future;
  }
}

class _OkClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = utf8.encode('{"choices":[{"message":{"content":"ok"}}]}');
    return http.StreamedResponse(Stream.value(body), 200);
  }
}
