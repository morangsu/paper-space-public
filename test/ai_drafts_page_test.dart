import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_drafts_page.dart';
import 'package:paper_space/features/ai/ai_repository.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/decks/models.dart';

/// 草稿审阅页的卡型渲染与入库（阶段④ 卡型扩展）。
void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.inMemory();
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
  });
  tearDown(() async => db.close());

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          // 入库要用当前科目；测试里不走 decksProvider 的异步加载，直接给一个。
          currentDeckProvider.overrideWithValue(
            Deck(
              id: 1,
              name: '日语 N2',
              config: DeckConfig.defaults,
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const AiDraftsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('三种卡型都能渲染出各自的内容', (tester) async {
    final repo = DriftAiRepository(db);
    await repo.addDraft(front: '正反面卡', back: '背面内容');
    await repo.addDraft(
      front: '駅へ行きます',
      back: '',
      modelType: NoteModelType.cloze,
      fields: {'text': '駅{{c1::へ}}行きます。'},
    );
    await repo.addDraft(
      front: '哪个是供能细胞器？',
      back: '',
      modelType: NoteModelType.choice,
      fields: {
        'question': '哪个是供能细胞器？',
        'options': ['线粒体', '核糖体'],
        'answer': 0,
      },
    );

    await pumpPage(tester);

    // 正反面：前后都显示。
    expect(find.text('正反面卡'), findsOneWidget);
    expect(find.text('背面内容'), findsOneWidget);
    // 填空：显示原始标记 + 空的数量。
    expect(find.textContaining('駅{{c1::へ}}行きます。'), findsOneWidget);
    expect(find.textContaining('共 1 个空'), findsOneWidget);
    // 选择题：题干 + 选项 + 正确项标记。
    expect(find.text('哪个是供能细胞器？'), findsOneWidget);
    expect(find.textContaining('A. 线粒体'), findsOneWidget);
    expect(find.textContaining('B. 核糖体'), findsOneWidget);
  });

  testWidgets('编辑草稿能改内容并保留卡型', (tester) async {
    final repo = DriftAiRepository(db);
    await repo.addDraft(front: '旧正面', back: '旧背面');

    await pumpPage(tester);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '新正面');
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final drafts = await repo.listDrafts();
    expect(drafts, hasLength(1));
    expect(drafts.first.front, '新正面');
    expect(drafts.first.modelType, NoteModelType.basic);
  });

  testWidgets('填空草稿入库后生成填空卡而不是正反面卡', (tester) async {
    final repo = DriftAiRepository(db);
    await repo.addDraft(
      front: '駅へ行きます',
      back: '',
      modelType: NoteModelType.cloze,
      fields: {'text': '駅{{c1::へ}}行きます。'},
    );

    await pumpPage(tester);
    // 先勾选草稿（点卡片本体），再入库。
    await tester.tap(find.textContaining('駅{{c1::へ}}行きます。').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('入库所选'));
    await tester.pumpAndSettle();

    // 入库后卡片应存在，且笔记是 cloze 类型。
    final notes = await db.select(db.notes).get();
    expect(notes, hasLength(1));
    expect(notes.first.modelType, 'cloze');
    final cards = await db.select(db.cards).get();
    expect(cards, hasLength(1));
  });

  testWidgets('选择题草稿入库后生成选择题卡', (tester) async {
    final repo = DriftAiRepository(db);
    await repo.addDraft(
      front: '哪个是供能细胞器？',
      back: '',
      modelType: NoteModelType.choice,
      fields: {
        'question': '哪个是供能细胞器？',
        'options': ['线粒体', '核糖体'],
        'answer': 1,
      },
    );

    await pumpPage(tester);
    await tester.tap(find.text('哪个是供能细胞器？').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('入库所选'));
    await tester.pumpAndSettle();

    final notes = await db.select(db.notes).get();
    expect(notes, hasLength(1));
    expect(notes.first.modelType, 'choice');
  });
}
