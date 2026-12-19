import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_bank_page.dart';
import 'package:paper_space/features/practice/practice_exam.dart';
import 'package:paper_space/features/practice/practice_exam_page.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeData _data() => const PracticeData(
  banks: [
    PracticeBank(
      id: 'b1',
      title: '模拟考测试题库',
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
          type: PracticeQuestionType.fill,
          stem: '2+2=?',
          blanks: [
            ['4'],
          ],
        ),
      ],
    ),
  ],
);

class _FlakyMemoryStore extends MemoryPracticeStore {
  _FlakyMemoryStore(super.initial);

  bool failNextSave = false;
  int saveAttempts = 0;

  @override
  Future<void> save(PracticeData data) async {
    saveAttempts++;
    if (failNextSave) {
      failNextSave = false;
      throw const PracticeStoreException('磁盘已满');
    }
    await super.save(data);
  }
}

Widget _wrap(Widget child, MemoryPracticeStore store) => ProviderScope(
  overrides: [practiceStoreProvider.overrideWithValue(store)],
  child: MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: child,
  ),
);

void main() {
  testWidgets('模拟考：答题后统一交卷，显示成绩并更新统计', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeExamPage(
          bankId: 'b1',
          count: 2,
          shuffle: false,
          timeLimitMinutes: 20,
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1+1=?'), findsOneWidget);
    expect(find.textContaining('第 1 / 2 题'), findsOneWidget);
    expect(find.text('回答正确'), findsNothing);

    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('下一题'));
    await tester.pumpAndSettle();
    expect(find.text('2+2=?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4');
    await tester.pump();

    await tester.tap(find.text('交卷'));
    await tester.pumpAndSettle();
    expect(find.text('交卷？'), findsOneWidget);
    await tester.tap(find.text('确认交卷'));
    await tester.pumpAndSettle();

    expect(find.text('模拟考成绩'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('全部答对，没有错题。'), findsOneWidget);
    final data = await store.load();
    expect(data.activeExam, isNull);
    expect(data.examHistory, hasLength(1));
    expect(data.examHistory.single.correct, 2);
    expect(data.statsFor('b1', 'q1').attempts, 1);
    expect(data.statsFor('b1', 'q1').correct, 1);
    expect(data.statsFor('b1', 'q2').correct, 1);
  });

  testWidgets('模拟考：未作答按答错统计并显示在错题回顾', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeExamPage(
          bankId: 'b1',
          count: 2,
          shuffle: false,
          timeLimitMinutes: 20,
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('下一题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交卷'));
    await tester.pumpAndSettle();
    expect(find.textContaining('还有 1 题未作答'), findsOneWidget);
    await tester.tap(find.text('确认交卷'));
    await tester.pumpAndSettle();

    expect(find.text('模拟考成绩'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('错题回顾（1）'), findsOneWidget);
    expect(find.text('第 2 题'), findsOneWidget);
    expect(find.text('未作答'), findsWidgets);
    expect(
      find.byKey(const ValueKey('practice-exam-redo-wrong')),
      findsOneWidget,
    );
    expect(find.textContaining('重练本次错题'), findsOneWidget);
    final data = await store.load();
    final q2 = data.statsFor('b1', 'q2');
    expect(q2.wrong, 1);
    expect(q2.lastAnswer, '未作答');
    expect(q2.lastCorrect, isFalse);
  });

  testWidgets('模拟考：继续考试恢复题序和已填答案', (tester) async {
    final base = _data();
    final active = PracticeExamSession(
      bankId: 'b1',
      questionIds: const ['q1', 'q2'],
      index: 1,
      startedAt: DateTime.now().toUtc().millisecondsSinceEpoch - 5000,
      timeLimitMs: 20 * 60 * 1000,
      optionSeed: 9,
      answers: const {
        'q1': PracticeExamAnswer(selectedOptions: [1]),
      },
    );
    final store = MemoryPracticeStore(base.copyWith(activeExam: active));
    await tester.pumpWidget(
      _wrap(const PracticeExamPage(bankId: 'b1', resume: true), store),
    );
    await tester.pumpAndSettle();
    expect(find.text('2+2=?'), findsOneWidget);
    expect(find.textContaining('第 2 / 2 题'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4');
    await tester.pump();
    await tester.tap(find.text('交卷'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认交卷'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
  });

  testWidgets('模拟考：限时到点自动交卷', (tester) async {
    var now = 1000000;
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        PracticeExamPage(
          bankId: 'b1',
          count: 1,
          shuffle: false,
          timeLimitMinutes: 1,
          now: () => now,
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1+1=?'), findsOneWidget);
    now += 61000;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('模拟考成绩'), findsOneWidget);
    expect(find.text('时间到，已自动交卷。'), findsOneWidget);
    final data = await store.load();
    expect(data.examHistory.single.autoSubmitted, isTrue);
    expect(data.examHistory.single.unanswered, 1);
    expect(data.statsFor('b1', 'q1').wrong, 1);
  });

  testWidgets('模拟考：到点自动交卷失败后不自动重试，保留页面可手动交卷', (tester) async {
    var now = 1000000;
    final store = _FlakyMemoryStore(_data());
    await tester.pumpWidget(
      _wrap(
        PracticeExamPage(
          bankId: 'b1',
          count: 1,
          shuffle: false,
          timeLimitMinutes: 1,
          now: () => now,
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    store.failNextSave = true;
    now += 61000;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('交卷失败'), findsOneWidget);
    expect(find.text('模拟考成绩'), findsNothing);
    final attemptsAfterFailure = store.saveAttempts;
    now += 5000;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(store.saveAttempts, attemptsAfterFailure, reason: '不应自动重试');
    expect(find.text('模拟考成绩'), findsNothing);
    expect(find.text('交卷'), findsOneWidget, reason: '仍可手动交卷');
  });

  testWidgets('题库页显示模拟考入口、薄弱分布与最近记录', (tester) async {
    final bank = _data().banks.single;
    final record = gradePracticeExam(
      bank: bank,
      session: PracticeExamSession(
        bankId: 'b1',
        questionIds: const ['q1', 'q2'],
        startedAt: 1000,
        timeLimitMs: 600000,
        answers: const {
          'q1': PracticeExamAnswer(selectedOptions: [1]),
        },
      ),
      submittedAt: 2000,
      autoSubmitted: false,
      id: 'r1',
    );
    final store = MemoryPracticeStore(
      PracticeData(
        banks: [bank],
        stats: {
          statsKey('b1', 'q1'): const PracticeQuestionStats(
            attempts: 3,
            wrong: 3,
            lastCorrect: false,
          ),
        },
        examHistory: [record],
      ),
    );
    await tester.pumpWidget(_wrap(const PracticeBankPage(bankId: 'b1'), store));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('模拟考（限时组卷）'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('模拟考（限时组卷）'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('反复错 1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('薄弱题分布（1）'), findsOneWidget);
    expect(find.text('反复错 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('最近模拟考'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('最近模拟考'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('practice-export-exam-history')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('practice-exam-record-r1')));
    await tester.pumpAndSettle();
    expect(find.text('模拟考记录'), findsOneWidget);
    expect(find.text('2+2=?'), findsOneWidget);
    expect(find.byKey(const ValueKey('exam-record-redo')), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('模拟考（限时组卷）'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('模拟考（限时组卷）'));
    await tester.pumpAndSettle();
    expect(find.text('模拟考设置'), findsOneWidget);
    expect(find.text('开始模拟考'), findsOneWidget);
  });

  testWidgets('模拟考在 360×800 窄屏渲染与成绩页无溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeExamPage(
          bankId: 'b1',
          count: 2,
          shuffle: false,
          timeLimitMinutes: 20,
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1+1=?'), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('下一题'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '4');
    await tester.pump();
    await tester.tap(find.text('交卷'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认交卷'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('模拟考成绩'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
  });
}
