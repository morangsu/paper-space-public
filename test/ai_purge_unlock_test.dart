import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/ai/ai_secret_store.dart';
import 'package:paper_space/features/ai/ai_settings_page.dart';

/// v3.0 契约 §2.4：彻底清除的二次确认必须「手输点什么」才解锁删除按钮。
///
/// 真机上没法验这一条：adb 的 input text 传中文会抛
/// java.lang.NullPointerException（InputShellCommand.sendText），
/// 系统输入法也不一定切得到中文。所以这里直接驱动 widget。
///
/// 解锁词接受「删除」或 delete（不分大小写）：只认中文会让非中文输入法
/// 用户永远点不到删除按钮，那是可访问性缺陷，不是防误触。
void main() {
  late AppDatabase db;
  late DriftAiRepository repo;

  setUp(() async {
    db = AppDatabase.inMemory();
    repo = DriftAiRepository(db);
    final s1 = await repo.createSession(title: '会话一');
    final s2 = await repo.createSession(title: '会话二');
    for (final s in [s1, s2]) {
      await repo.appendMessage(
        sessionId: s.id,
        role: AiRole.user,
        content: '消息',
      );
    }
    await repo.appendMessage(
      sessionId: s1.id,
      role: AiRole.assistant,
      content: '第二条消息',
    );
  });
  tearDown(() async => db.close());

  // 密钥存储换成内存实现：真实实现走 Keystore 平台通道，测试里永不返回，
  // 页面会卡在 _loading 的转圈上（pumpAndSettle 超时）。
  Widget wrap() => ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      aiSecretStoreProvider.overrideWithValue(InMemoryAiSecretStore()),
    ],
    child: MaterialApp(
      theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
      home: const AiSettingsPage(),
    ),
  );

  /// 滚到底部的「彻底清除 AI 对话」并点开确认框。
  Future<void> openPurgeDialog(WidgetTester tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, '彻底清除 AI 对话');
    await tester.dragUntilVisible(
      tile,
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('彻底清除 AI 对话？'), findsOneWidget);
  }

  bool deleteEnabled(WidgetTester tester) {
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '删除'),
    );
    return button.onPressed != null;
  }

  Finder dialogField() => find.byType(TextField).last;

  testWidgets('确认框先报数量，且删除按钮默认禁用', (tester) async {
    await openPurgeDialog(tester);

    // 文案要点出真实数量，否则用户不知道自己在删什么。
    expect(find.textContaining('2 个会话'), findsOneWidget);
    expect(find.textContaining('3 条消息'), findsOneWidget);
    expect(deleteEnabled(tester), isFalse);
  });

  testWidgets('输错不解锁：del 仍然禁用', (tester) async {
    await openPurgeDialog(tester);

    await tester.enterText(dialogField(), 'del');
    await tester.pumpAndSettle();

    expect(deleteEnabled(tester), isFalse);
    // 没点删除，数据还在。
    expect(await repo.listSessions(limit: 100), hasLength(2));
  });

  testWidgets('输入 delete 解锁，点删除后会话与消息物理清空', (tester) async {
    await openPurgeDialog(tester);

    await tester.enterText(dialogField(), 'delete');
    await tester.pumpAndSettle();
    expect(deleteEnabled(tester), isTrue);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('已彻底清除'), findsOneWidget);
    expect(await repo.listSessions(limit: 100), isEmpty);
    // 物理删除：ai_messages 里一条不剩。
    final rows = await db
        .customSelect('SELECT COUNT(*) AS c FROM ai_messages')
        .getSingle();
    expect(rows.read<int>('c'), 0);
  });

  testWidgets('输入中文「删除」同样解锁（契约原文）', (tester) async {
    await openPurgeDialog(tester);

    await tester.enterText(dialogField(), '删除');
    await tester.pumpAndSettle();

    expect(deleteEnabled(tester), isTrue);
  });

  testWidgets('取消不删：点取消后数据完好', (tester) async {
    await openPurgeDialog(tester);

    await tester.enterText(dialogField(), 'delete');
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('彻底清除 AI 对话？'), findsNothing);
    expect(await repo.listSessions(limit: 100), hasLength(2));
  });
}
