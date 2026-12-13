import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_config_store.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/ai/ai_secret_store.dart';
import 'package:paper_space/features/ai/ai_session_page.dart';
import 'package:paper_space/features/decks/models.dart';

/// 契约 §3.6：失败后「重试」必须是**同一条提问**再来一次，
/// 而不是在会话里插第二条一模一样的用户消息。
///
/// 失败态是真实制造的：Base URL 指向本机一个没人监听的端口，
/// 连接被拒 —— 不需要网络，也不需要真 key。
void main() {
  late AppDatabase db;
  late DriftAiRepository repo;
  late InMemoryAiSecretStore secrets;

  setUp(() async {
    db = AppDatabase.inMemory();
    repo = DriftAiRepository(db);
    // 必须**真的**有密钥：会话页按 isReady（总开关 && 有密钥 && 有模型）判可发。
    secrets = InMemoryAiSecretStore();
    await secrets.saveApiKey('sk-test-not-a-real-key');
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
  });
  tearDown(() async => db.close());

  testWidgets('重试复用同一条用户消息，不会重复插入', (tester) async {
    final session = await repo.createSession(title: '重试验证');
    // 配置「看起来就绪」：有密钥 + 总开关开，否则发送按钮是禁用的；
    // Base URL 指向本机没人监听的端口，让请求必定失败。
    await AiCloudConfigStore(db).save(
      const AiCloudConfig(
        enabled: true,
        provider: AiProvider.deepseek,
        model: 'deepseek-flash',
        baseUrl: 'http://127.0.0.1:9/v1',
        hasApiKey: true,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          currentDeckProvider.overrideWithValue(
            Deck(
              id: 1,
              name: '日语 N2',
              config: DeckConfig.defaults,
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
          aiSecretStoreProvider.overrideWithValue(secrets),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: AiSessionPage(sessionId: session.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '线粒体是什么');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('重试').evaluate().isNotEmpty) break;
    }

    final afterFail = await repo.listMessages(session.id);
    expect(
      afterFail.where((m) => m.role == AiRole.user).length,
      1,
      reason: '失败后会话里应只有一条用户消息',
    );
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final afterRetry = await repo.listMessages(session.id);
    expect(
      afterRetry.where((m) => m.role == AiRole.user).length,
      1,
      reason: '重试必须复用同一条消息，不能再插一条',
    );
    // 错误条也还在（这次重试同样失败），说明重试真的发起了请求。
    expect(find.text('重试'), findsWidgets);

    // **连续重试第二次**：真机上这里曾经又插了一条（_failedMessageId 被
    // 重试分支清空后拿不回来）。这条断言就是为它加的。
    await tester.tap(find.text('重试'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final afterRetry2 = await repo.listMessages(session.id);
    expect(
      afterRetry2.where((m) => m.role == AiRole.user).length,
      1,
      reason: '连续重试也不该多出用户消息',
    );
    // 重试后输入框必须清空：它还留着原文的话，用户再按一次发送就又插一条。
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      isEmpty,
      reason: '重试后输入框应已清空',
    );
  });
}
