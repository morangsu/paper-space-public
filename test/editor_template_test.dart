import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/cards/editor_page.dart';
import 'package:paper_space/features/cards/templates.dart';
import 'package:paper_space/features/decks/models.dart';

/// v3.1.0 契约 §2.8：编辑器的模板选择条。
///
/// 内置三个 + 自定义，末尾有「管理模板」入口。
void main() {
  late AppDatabase db;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    deckId = await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
  });
  tearDown(() async => db.close());

  // 必须用 GoRouter：_save 成功后调 context.canPop()，
  // 裸 MaterialApp 没有 router，会抛「No GoRouter found in context」。
  Widget wrap(Widget child) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (context, state) => child),
        GoRoute(
          path: '/library',
          builder: (context, state) => const Scaffold(body: Text('卡库')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        currentDeckProvider.overrideWithValue(
          Deck(
            id: deckId,
            name: '日语 N2',
            config: DeckConfig.defaults,
            createdAt: DateTime(2026, 1, 1),
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        routerConfig: router,
      ),
    );
  }

  testWidgets('新卡页显示三个内置模板 + 管理模板入口', (tester) async {
    await tester.pumpWidget(wrap(const EditorPage()));
    await tester.pumpAndSettle();

    expect(find.text('正反面'), findsOneWidget);
    expect(find.text('填空'), findsOneWidget);
    expect(find.text('选择'), findsOneWidget);
    expect(find.text('管理模板'), findsOneWidget);
  });

  testWidgets('自定义模板出现在选择条里', (tester) async {
    await TemplateStore(db).create(
      name: '单词卡',
      fields: const [
        TemplateField(key: 'word', label: '单词'),
        TemplateField(key: 'meaning', label: '释义'),
      ],
    );

    await tester.pumpWidget(wrap(const EditorPage()));
    await tester.pumpAndSettle();

    expect(find.text('单词卡'), findsOneWidget);
  });

  testWidgets('自定义模板卡能保存（不报「正面和背面都不能为空」）', (tester) async {
    // 真机 bug：选了自定义模板，保存时却仍在校验 front/back，
    // 而这两个输入框根本没显示 → 用户永远存不进去。
    await TemplateStore(db).create(
      name: '单词卡',
      fields: const [TemplateField(key: 'word', label: '单词')],
    );

    await tester.pumpWidget(wrap(const EditorPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('单词卡'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'hello');
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存卡片'));
    await tester.pumpAndSettle();

    expect(find.text('正面和背面都不能为空'), findsNothing);

    final rows = await db
        .customSelect(
          "SELECT fields_json FROM notes WHERE model_type = 'custom'",
        )
        .get();
    expect(rows, hasLength(1), reason: '自定义模板卡应该真的存进去了');
    expect(rows.first.read<String>('fields_json'), contains('hello'));
  });

  testWidgets('自定义模板字段全空时拒绝保存', (tester) async {
    await TemplateStore(db).create(
      name: '单词卡',
      fields: const [TemplateField(key: 'word', label: '单词')],
    );

    await tester.pumpWidget(wrap(const EditorPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('单词卡'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存卡片'));
    await tester.pumpAndSettle();

    expect(find.text('至少要填一个字段'), findsOneWidget);
    final rows = await db
        .customSelect("SELECT id FROM notes WHERE model_type = 'custom'")
        .get();
    expect(rows, isEmpty);
  });

  testWidgets('选中自定义模板后，字段按模板动态渲染', (tester) async {
    await TemplateStore(db).create(
      name: '单词卡',
      fields: const [
        TemplateField(key: 'word', label: '单词'),
        TemplateField(key: 'meaning', label: '释义'),
        TemplateField(key: 'example', label: '例句'),
      ],
    );

    await tester.pumpWidget(wrap(const EditorPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('单词卡'));
    await tester.pumpAndSettle();

    // 三个字段标签都出现（内置正反面只有两个）。
    expect(find.text('单词'), findsOneWidget);
    expect(find.text('释义'), findsOneWidget);
    expect(find.text('例句'), findsOneWidget);
  });
}
