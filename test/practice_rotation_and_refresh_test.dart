import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app_shell.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_bank_page.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_session_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';

class _Counter extends StatefulWidget {
  const _Counter();
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int value = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text('count=$value'),
          TextButton(onPressed: () => setState(() => value++), child: const Text('inc')),
        ],
      ),
    );
  }
}

const _bank = PracticeBank(
  id: 'b1',
  title: '题库',
  source: '',
  createdAt: 0,
  questions: [
    PracticeQuestion(
      id: 'q1',
      chapter: '第一章',
      type: PracticeQuestionType.single,
      stem: '单选一',
      options: ['正确项', '错误项'],
      correctOptions: [0],
    ),
    PracticeQuestion(
      id: 'q2',
      chapter: '第一章',
      type: PracticeQuestionType.fill,
      stem: '填空一',
      blanks: [
        ['x'],
      ],
    ),
  ],
);

void main() {
  testWidgets('ShelledPage 跨断点切换时保留页面 State', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const ShelledPage(child: _Counter()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('inc'));
    await tester.pump();
    await tester.tap(find.text('inc'));
    await tester.pump();
    expect(find.text('count=2'), findsOneWidget);
    // 竖屏手机 -> 横屏（触发宽屏导航壳）
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.text('count=2'), findsOneWidget);
    // 再切回竖屏
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('count=2'), findsOneWidget);
  });

  testWidgets('筛选题型练完退出后错题统计应立即刷新', (tester) async {
    final store = MemoryPracticeStore(const PracticeData(banks: [_bank]));
    final router = GoRouter(
      initialLocation: '/practice/bank/b1',
      routes: [
        GoRoute(
          path: '/practice/bank/:id',
          builder: (context, state) => const PracticeBankPage(bankId: 'b1'),
        ),
        GoRoute(
          path: '/practice/session/:id',
          builder: (context, state) => PracticeSessionPage(
            bankId: 'b1',
            types: {
              for (final raw in (state.uri.queryParameters['types'] ?? '').split(','))
                if (parsePracticeQuestionType(raw) != null)
                  parsePracticeQuestionType(raw)!,
            },
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [practiceStoreProvider.overrideWithValue(store)],
        child: MaterialApp.router(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-type-fill')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始练习（1 题）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('错误项'));
    await tester.pump();
    await tester.tap(find.text('提交答案'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出并保存'));
    await tester.pumpAndSettle();
    expect(find.textContaining('错题 1 道'), findsWidgets);
  });
}
