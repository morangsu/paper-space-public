import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_bank_page.dart';
import 'package:paper_space/features/practice/practice_import.dart';
import 'package:paper_space/features/practice/practice_import_editor.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeData _data() => PracticeData(
  banks: const [
    PracticeBank(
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
          options: ['1', '2'],
          correctOptions: [1],
        ),
        PracticeQuestion(
          id: 'q2',
          chapter: '第二章',
          type: PracticeQuestionType.single,
          stem: '2+2=?',
          options: ['3', '4'],
          correctOptions: [1],
        ),
      ],
    ),
  ],
);

Widget _wrap(Widget child, MemoryPracticeStore store) => ProviderScope(
  overrides: [practiceStoreProvider.overrideWithValue(store)],
  child: MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: child,
  ),
);

Finder _fieldWithLabel(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

void main() {
  testWidgets('题库页支持搜索、清除与题号定位', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(_wrap(const PracticeBankPage(bankId: 'b1'), store));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tab, '题库'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, '题库'));
    await tester.pumpAndSettle();
    expect(find.textContaining('找到 2 / 2 题'), findsOneWidget);
    expect(find.text('1+1=?'), findsOneWidget);
    expect(find.text('2+2=?'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '2+2');
    await tester.pump();
    expect(find.textContaining('找到 1 / 2 题'), findsOneWidget);
    expect(find.text('2+2=?'), findsOneWidget);
    expect(find.text('1+1=?'), findsNothing);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    expect(find.textContaining('找到 2 / 2 题'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), '1');
    await tester.tap(find.byTooltip('定位题号'));
    await tester.pump();
    expect(find.text('第 1 题'), findsOneWidget);
    expect(find.textContaining('找到 1 / 2 题'), findsOneWidget);
    expect(find.text('1+1=?'), findsOneWidget);
    expect(find.text('2+2=?'), findsNothing);

    await tester.tap(find.text('1+1=?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('正确答案：'), findsOneWidget);
    expect(find.text('练这题'), findsOneWidget);
  });

  testWidgets('导入预览支持逐题编辑、统一章节、移除与确认返回', (tester) async {
    final result = PracticeImportResult(
      title: '原始题库',
      source: '老师题库',
      questions: [
        const PracticeQuestion(
          id: 'q1',
          chapter: '第一章',
          type: PracticeQuestionType.single,
          stem: '1+1=?',
          options: ['1', '2'],
          correctOptions: [1],
        ),
        const PracticeQuestion(
          id: 'q2',
          chapter: '第二章',
          type: PracticeQuestionType.single,
          stem: '2+2=?',
          options: ['3', '4'],
          correctOptions: [1],
        ),
      ],
    );
    final results = <PracticeImportResult>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  final edited = await showDialog<PracticeImportResult>(
                    context: context,
                    builder: (context) =>
                        PracticeImportPreviewDialog(result: result),
                  );
                  if (edited != null) results.add(edited);
                },
                child: const Text('打开预览'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开预览'));
    await tester.pumpAndSettle();
    expect(find.text('导入预览'), findsOneWidget);
    expect(find.text('导入 2 题'), findsOneWidget);

    await tester.tap(find.byTooltip('编辑第 1 题'));
    await tester.pumpAndSettle();
    expect(find.text('编辑第 1 题'), findsOneWidget);
    await tester.enterText(_fieldWithLabel('章节'), '修改章节');
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(find.text('单选 · 修改章节'), findsOneWidget);

    await tester.tap(find.text('统一章节'));
    await tester.pumpAndSettle();
    await tester.enterText(_fieldWithLabel('章节名称'), '统一章节');
    await tester.tap(find.text('应用到全部题目'));
    await tester.pumpAndSettle();
    expect(find.text('已将 2 题章节设为「统一章节」'), findsOneWidget);
    expect(find.text('单选 · 统一章节'), findsNWidgets(2));

    await tester.ensureVisible(find.byTooltip('移除第 2 题'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('移除第 2 题'));
    await tester.pump();
    expect(find.text('导入 1 题'), findsOneWidget);
    await tester.tap(find.text('导入 1 题'));
    await tester.pumpAndSettle();
    expect(results, hasLength(1));
    expect(results.single.title, '原始题库');
    expect(results.single.questions, hasLength(1));
    expect(results.single.questions.single.chapter, '统一章节');
    expect(results.single.questions.single.id, 'q1');
  });
}
