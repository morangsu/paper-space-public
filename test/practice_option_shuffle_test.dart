import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/option_order.dart';
import 'package:paper_space/core/option_shuffle_store.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/practice/practice_bank_page.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_session_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';

const _options = ['甲', '乙', '丙', '丁'];

PracticeData _data({PracticeActiveSession? activeSession}) => PracticeData(
  banks: const [
    PracticeBank(
      id: 'b1',
      title: '选项随机测试',
      source: '',
      createdAt: 0,
      questions: [
        PracticeQuestion(
          id: 'q1',
          chapter: '第一章',
          type: PracticeQuestionType.single,
          stem: '选出丙',
          options: _options,
          correctOptions: [2],
        ),
      ],
    ),
  ],
  activeSession: activeSession,
);

void main() {
  testWidgets('选项随机默认开启：按稳定顺序显示，提交仍记录原始顺序字母', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryPracticeStore(
      _data(
        activeSession: const PracticeActiveSession(
          bankId: 'b1',
          questionIds: ['q1'],
          index: 0,
          optionSeed: 2,
        ),
      ),
    );
    final shuffle = MemoryOptionShuffleStore(initial: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceStoreProvider.overrideWithValue(store),
          optionShuffleStoreProvider.overrideWithValue(shuffle),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(bankId: 'b1', resume: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final expected = optionDisplayOrder(
      options: _options,
      seed: '2:q1',
      enabled: true,
    );
    expect(expected, [2, 1, 0, 3]);
    final ys = [
      for (final index in expected)
        tester.getTopLeft(find.text(_options[index])).dy,
    ];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]));
    }
    expect(
      tester.getTopLeft(find.text('丙')).dy,
      lessThan(tester.getTopLeft(find.text('甲')).dy),
    );
    await tester.tap(find.text('丙'));
    await tester.pump();
    await tester.tap(find.text('提交答案'));
    await tester.pumpAndSettle();
    expect(find.text('回答正确'), findsOneWidget);
    // 当前反馈按显示顺序（丙在显示位置 A），而非原始顺序 C。
    expect(find.text('你的答案：A'), findsOneWidget);
    expect(find.text('正确答案：A'), findsOneWidget);
    final data = await store.load();
    // 丙是原始顺序 C；虽然它在本次显示里是 A，历史仍记录原始字母 C。
    expect(data.statsFor('b1', 'q1').lastAnswer, 'C');
    final active = data.activeSession;
    expect(active?.optionSeed, 2);
  });

  testWidgets('关闭选项随机时保持原始顺序', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryPracticeStore(
      _data(
        activeSession: const PracticeActiveSession(
          bankId: 'b1',
          questionIds: ['q1'],
          index: 0,
          optionSeed: 2,
        ),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceStoreProvider.overrideWithValue(store),
          optionShuffleStoreProvider.overrideWithValue(
            MemoryOptionShuffleStore(initial: false),
          ),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeSessionPage(bankId: 'b1', resume: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ys = [
      for (final text in _options) tester.getTopLeft(find.text(text)).dy,
    ];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]));
    }
  });

  testWidgets('题库页选项随机开关默认选中，并写回共享 store', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryPracticeStore(_data());
    final shuffle = MemoryOptionShuffleStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceStoreProvider.overrideWithValue(store),
          optionShuffleStoreProvider.overrideWithValue(shuffle),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const PracticeBankPage(bankId: 'b1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(FilterChip, '选项随机');
    expect(chip, findsOneWidget);
    expect(tester.widget<FilterChip>(chip).selected, isTrue);
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(await shuffle.load(), isFalse);
    expect(tester.widget<FilterChip>(chip).selected, isFalse);
  });
}
