import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_client.dart';
import 'package:paper_space/features/ai/ai_config_store.dart';
import 'package:paper_space/features/ai/ai_secret_store.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_session_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';

class _FakeAiClient implements AiClient {
  _FakeAiClient(this.reply);
  final String reply;
  int calls = 0;
  AiChatRequest? lastRequest;

  @override
  Future<String> complete(
    AiChatRequest request, {
    required String apiKey,
  }) async {
    calls++;
    lastRequest = request;
    return reply;
  }

  @override
  void cancel() {}
}

const _bank = PracticeBank(
  id: 'b1',
  title: '测试题库',
  source: '',
  createdAt: 0,
  questions: [
    PracticeQuestion(
      id: 'q1',
      chapter: '第一章',
      type: PracticeQuestionType.single,
      stem: '1+1=?',
      options: ['1', '2', '3'],
      correctOptions: [1],
    ),
  ],
);

Future<void> _configureAi(
  InMemoryAiSecretStore secrets,
  AiCloudConfigStore configStore,
) async {
  await secrets.saveApiKey('sk-test');
  await configStore.save(
    const AiCloudConfig(
      enabled: true,
      provider: AiProvider.deepseek,
      model: 'deepseek-flash',
      baseUrl: 'https://api.deepseek.com/v1',
    ),
  );
}

Widget _app({
  required MemoryPracticeStore store,
  required _FakeAiClient client,
  required InMemoryAiSecretStore secrets,
  required AiCloudConfigStore configStore,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      practiceStoreProvider.overrideWithValue(store),
      aiSecretStoreProvider.overrideWithValue(secrets),
      aiCloudConfigStoreProvider.overrideWithValue(configStore),
    ],
    child: MaterialApp(
      theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
      home: PracticeSessionPage(
        bankId: 'b1',
        questionId: 'q1',
        aiClientFactory: ({
          required String baseUrl,
          required Duration timeout,
        }) => client,
      ),
    ),
  );
}

void main() {
  testWidgets('AI 快速回答悬浮显示、只读不记统计，并可复制本题', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final store = MemoryPracticeStore(const PracticeData(banks: [_bank]));
    final secrets = InMemoryAiSecretStore();
    final configStore = AiCloudConfigStore(db);
    await _configureAi(secrets, configStore);
    final client = _FakeAiClient('{"answer":"第二项","explanation":"因为 1+1=2"}');

    String? copiedText;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      _app(
        store: store,
        client: client,
        secrets: secrets,
        configStore: configStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('practice-ai-answer-panel')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('practice-ai-answer-panel')),
      findsOneWidget,
    );
    expect(find.text('第二项'), findsOneWidget);
    expect(find.text('因为 1+1=2'), findsOneWidget);
    expect(find.text('AI 生成，仅供参考'), findsOneWidget);
    expect(client.calls, 1);
    expect((await store.load()).statsFor('b1', 'q1').attempts, 0);
    final cached = await store.loadAiAnswers();
    expect(cached.containsKey('b1::q1'), isTrue);
    expect(cached['b1::q1']!.answer, '第二项');

    await tester.tap(find.byKey(const ValueKey('practice-copy-question')));
    await tester.pump();
    expect(copiedText, contains('1+1=?'));
    expect(copiedText, contains('. 1'));
    expect(copiedText, contains('. 2'));
    expect(copiedText, isNot(contains('第二项')));
    expect(find.text('已复制本题'), findsOneWidget);
  });

  testWidgets('AI 回答缓存跨页面重建可用且不重复调用 AI', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final store = MemoryPracticeStore(const PracticeData(banks: [_bank]));
    final secrets = InMemoryAiSecretStore();
    final configStore = AiCloudConfigStore(db);
    await _configureAi(secrets, configStore);
    final client = _FakeAiClient('{"answer":"第二项","explanation":"因为 1+1=2"}');

    await tester.pumpWidget(
      _app(
        store: store,
        client: client,
        secrets: secrets,
        configStore: configStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();
    expect(client.calls, 1);

    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-close')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('practice-ai-answer-panel')),
      findsNothing,
    );

    // 重新点开：命中缓存，不调用 AI。
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();
    expect(client.calls, 1);
    expect(find.text('第二项'), findsOneWidget);
    expect(find.text('缓存'), findsOneWidget);

    // 模拟页面/应用重建，缓存仍从本地存储读取。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _app(
        store: store,
        client: client,
        secrets: secrets,
        configStore: configStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();
    expect(client.calls, 1);
    expect(find.text('第二项'), findsOneWidget);
    expect(find.text('缓存'), findsOneWidget);
  });

  testWidgets('AI 回答悬浮窗可拖动并调整大小', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final store = MemoryPracticeStore(const PracticeData(banks: [_bank]));
    final secrets = InMemoryAiSecretStore();
    final configStore = AiCloudConfigStore(db);
    await _configureAi(secrets, configStore);
    final client = _FakeAiClient('{"answer":"第二项","explanation":"因为 1+1=2"}');

    await tester.pumpWidget(
      _app(
        store: store,
        client: client,
        secrets: secrets,
        configStore: configStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('practice-ai-answer-panel'));
    final before = tester.getRect(panel);
    await tester.drag(
      find.byKey(const ValueKey('practice-ai-answer-drag')),
      const Offset(-40, 30),
    );
    await tester.pumpAndSettle();
    final moved = tester.getRect(panel);
    expect(moved.left, lessThan(before.left));
    expect(moved.top, greaterThan(before.top));

    await tester.drag(
      find.byKey(const ValueKey('practice-ai-answer-resize')),
      const Offset(35, 35),
    );
    await tester.pumpAndSettle();
    final resized = tester.getRect(panel);
    expect(resized.width, greaterThan(moved.width));
    expect(resized.height, greaterThan(moved.height));
  });

  testWidgets('宽屏下 AI 悬浮窗默认停在内容区右上角', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1300, 818);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final store = MemoryPracticeStore(const PracticeData(banks: [_bank]));
    final secrets = InMemoryAiSecretStore();
    final configStore = AiCloudConfigStore(db);
    await _configureAi(secrets, configStore);
    final client = _FakeAiClient('{"answer":"第二项","explanation":"因为 1+1=2"}');
    await tester.pumpWidget(
      _app(
        store: store,
        client: client,
        secrets: secrets,
        configStore: configStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();
    final rect = tester.getRect(
      find.byKey(const ValueKey('practice-ai-answer-panel')),
    );
    expect(rect.right, closeTo(1300 - 12, 0.6));
    expect(rect.top, closeTo(818 * 0.18, 0.6));
    expect(rect.width, closeTo(440, 0.6));
  });

  testWidgets('AI 配置未就绪时悬浮窗显示错误', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final store = MemoryPracticeStore(const PracticeData(banks: [_bank]));
    final secrets = InMemoryAiSecretStore();
    final configStore = AiCloudConfigStore(db);
    final client = _FakeAiClient('{"answer":"B","explanation":"x"}');

    await tester.pumpWidget(
      _app(
        store: store,
        client: client,
        secrets: secrets,
        configStore: configStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-ai-answer-button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('practice-ai-answer-panel')),
      findsOneWidget,
    );
    expect(find.textContaining('未填写云端 AI API Key'), findsOneWidget);
    expect(find.text('去设置 · AI'), findsOneWidget);
    expect(client.calls, 0);
  });
}
