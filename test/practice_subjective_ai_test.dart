import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/ai/ai_client.dart';
import 'package:paper_space/features/ai/ai_config_store.dart';
import 'package:paper_space/features/ai/ai_secret_store.dart';
import 'package:paper_space/features/practice/practice_ai_grader.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_repository.dart';
import 'package:paper_space/features/practice/practice_session_page.dart';
import 'package:paper_space/features/practice/practice_stats.dart';
import 'package:paper_space/features/practice/practice_store.dart';

class _FakeAiClient implements AiClient {
  _FakeAiClient(this.reply);
  final String reply;
  AiChatRequest? lastRequest;

  @override
  Future<String> complete(
    AiChatRequest request, {
    required String apiKey,
  }) async {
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
      options: ['1', '2'],
      correctOptions: [1],
    ),
    PracticeQuestion(
      id: 'q2',
      chapter: '第一章',
      type: PracticeQuestionType.single,
      stem: '2+2=?',
      options: ['3', '4'],
      correctOptions: [1],
    ),
    PracticeQuestion(
      id: 'fill1',
      chapter: '第一章',
      type: PracticeQuestionType.fill,
      stem: '1+1=__',
      blanks: [
        ['2', '二'],
      ],
      maxScore: 10,
    ),
    PracticeQuestion(
      id: 'subj1',
      chapter: '第一章',
      type: PracticeQuestionType.subjective,
      stem: '论述题',
      referenceAnswer: '参考答案',
      scoringPoints: ['要点'],
      maxScore: 10,
    ),
  ],
);

PracticeData _data({PracticeActiveSession? active}) =>
    PracticeData(banks: const [_bank], activeSession: active);

Widget _wrap(Widget page, MemoryPracticeStore store) => ProviderScope(
      overrides: [practiceStoreProvider.overrideWithValue(store)],
      child: MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: page,
      ),
    );

void main() {
  test('主观题低分进错题本，提分建议移除但不自动移除，可批量移出', () async {
    final repo = PracticeRepository(MemoryPracticeStore(_data()));
    await repo.recordSubjectiveAttempt(
      bankId: 'b1',
      questionId: 'subj1',
      score: 5,
      maxScore: 10,
      feedback: '要点不足',
      answer: '我的回答',
      source: 'ai',
    );
    var stats = (await repo.load()).statsFor('b1', 'subj1');
    expect(stats.subjectiveWrongInBook, isTrue);
    expect(stats.subjectiveRemovalRecommended, isFalse);
    expect(stats.lastSubjectiveAnswer, '我的回答');
    expect(stats.lastSubjectiveSource, 'ai');

    await repo.recordSubjectiveAttempt(
      bankId: 'b1',
      questionId: 'subj1',
      score: 8,
      maxScore: 10,
      source: 'manual',
    );
    stats = (await repo.load()).statsFor('b1', 'subj1');
    expect(stats.subjectiveWrongInBook, isTrue);
    expect(stats.subjectiveRemovalRecommended, isTrue);

    await repo.setWrongClearedMany('b1', const ['subj1']);
    stats = (await repo.load()).statsFor('b1', 'subj1');
    expect(stats.subjectiveWrongInBook, isFalse);

    await repo.recordSubjectiveAttempt(
      bankId: 'b1',
      questionId: 'subj1',
      score: 4,
      maxScore: 10,
    );
    stats = (await repo.load()).statsFor('b1', 'subj1');
    expect(stats.subjectiveWrongInBook, isTrue);
    expect(stats.subjectiveRemovalRecommended, isFalse);
  });

  test('AI 判分未就绪提示区分缺 Key、未启用与配置不完整', () {
    expect(
      practiceAiConfigError(
        hasApiKey: false,
        config: const AiCloudConfig(enabled: true),
      ),
      contains('未填写'),
    );
    expect(
      practiceAiConfigError(
        hasApiKey: true,
        config: const AiCloudConfig(enabled: false),
      ),
      contains('尚未启用'),
    );
    expect(
      practiceAiConfigError(
        hasApiKey: true,
        config: const AiCloudConfig(enabled: true, provider: AiProvider.custom),
      ),
      contains('配置不完整'),
    );
    expect(
      practiceAiConfigError(
        hasApiKey: true,
        config: const AiCloudConfig(enabled: true),
      ),
      isNull,
    );
  });

  test('填空题也可由 AI 判分，提示词包含可接受答案', () async {
    final client = _FakeAiClient('{"score": 9, "feedback": "正确"}');
    final fill = _bank.questionById('fill1')!;
    final grade = await const PracticeAiGrader().grade(
      question: fill,
      answer: '二',
      client: client,
      apiKey: 'sk-test',
      model: 'deepseek-flash',
    );
    expect(grade.score, 9);
    expect(client.lastRequest!.userMessage, contains('可接受答案'));
    expect(client.lastRequest!.userMessage, contains('2 / 二'));
  });

  test('断点快照与 AI 判分选择可 JSON 往返，未显式选择时保持 null', () {
    const session = PracticeActiveSession(
      bankId: 'b1',
      questionIds: ['q1', 'subj1'],
      index: 1,
      answeredIds: ['q1'],
      answers: {
        'q1': PracticeSessionAnswer(
          selectedOptions: [1],
          text: 'B',
          submitted: true,
          correct: true,
        ),
      },
      aiQuestionIds: ['subj1'],
    );
    final restored = PracticeActiveSession.fromJson(
      Map<String, dynamic>.from(
        jsonDecode(jsonEncode(session.toJson())) as Map,
      ),
    );
    expect(restored.answers['q1']?.correct, isTrue);
    expect(restored.answers['q1']?.selectedOptions, [1]);
    expect(restored.aiQuestionIds, ['subj1']);
    const legacy = PracticeActiveSession(
      bankId: 'b1',
      questionIds: ['q1'],
      index: 0,
    );
    final legacyRestored = PracticeActiveSession.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(legacy.toJson())) as Map),
    );
    expect(legacyRestored.aiQuestionIds, isNull);
    expect(legacyRestored.answers, isEmpty);
  });

  testWidgets('答题卡切回已答题目为只读回看且不重复计分', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeSessionPage(bankId: 'b1', questionIds: ['q1', 'q2']),
        store,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '提交答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '下一题'));
    await tester.pumpAndSettle();
    expect(find.text('2+2=?'), findsOneWidget);

    await tester.tap(find.byTooltip('答题卡'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('1')),
    );
    await tester.pumpAndSettle();
    expect(find.text('1+1=?'), findsOneWidget);
    expect(find.text('回答错误'), findsOneWidget);
    expect(find.text('提交答案'), findsNothing);
    expect(find.text('已答题目 · 只读回看；重做请从错题本或重新开始练习'), findsOneWidget);
    final data = await store.load();
    expect(data.statsFor('b1', 'q1').attempts, 1);
    expect(data.activeSession?.answers['q1']?.submitted, isTrue);

    await tester.tap(find.byTooltip('答题卡'));
    await tester.pumpAndSettle();
    final chipFinder = find.byKey(const ValueKey('practice-answer-chip-0'));
    final chip = tester.widget<Container>(chipFinder);
    final decoration = chip.decoration! as BoxDecoration;
    final border = decoration.border! as Border;
    final theme = PaperTheme.of(tester.element(chipFinder));
    expect(border.top.color, theme.colors.danger);
    expect(border.top.width, 2);
  });

  testWidgets('窄屏右上角 AI 判分开关不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeSessionPage(
          key: ValueKey('narrow-subj'),
          bankId: 'b1',
          questionIds: ['subj1'],
        ),
        store,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('practice-ai-toggle-subj1')),
      findsOneWidget,
    );
  });

  testWidgets('重新开始题库不使用旧断点的答案快照', (tester) async {
    final store = MemoryPracticeStore(
      _data(
        active: const PracticeActiveSession(
          bankId: 'b1',
          questionIds: ['q1', 'q2'],
          index: 0,
          answeredIds: ['q1'],
          objectiveCorrect: 1,
          answers: {
            'q1': PracticeSessionAnswer(
              selectedOptions: [1],
              text: 'B',
              submitted: true,
              correct: true,
            ),
          },
        ),
      ),
    );
    await tester.pumpWidget(
      _wrap(
        const PracticeSessionPage(bankId: 'b1', questionIds: ['q1', 'q2']),
        store,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1+1=?'), findsOneWidget);
    expect(find.text('回答正确'), findsNothing);
    expect(find.widgetWithText(FilledButton, '提交答案'), findsOneWidget);
    final data = await store.load();
    expect(data.activeSession?.answeredIds, isEmpty);
    expect(data.activeSession?.answers, isEmpty);
  });

  testWidgets('填空题默认关闭 AI 判分，主观题默认开启，可逐题切换', (tester) async {
    final fillStore = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeSessionPage(bankId: 'b1', questionIds: ['fill1']),
        fillStore,
      ),
    );
    await tester.pumpAndSettle();
    Switch toggle = tester.widget<Switch>(
      find.byKey(const ValueKey('practice-ai-toggle-fill1')),
    );
    expect(toggle.value, isFalse);
    expect(find.widgetWithText(FilledButton, '提交答案'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practice-ai-toggle-fill1')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'AI 判分'), findsOneWidget);

    final subjStore = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticeSessionPage(
          key: ValueKey('subj-page'),
          bankId: 'b1',
          questionIds: ['subj1'],
        ),
        subjStore,
      ),
    );
    await tester.pumpAndSettle();
    toggle = tester.widget<Switch>(
      find.byKey(const ValueKey('practice-ai-toggle-subj1')),
    );
    expect(toggle.value, isTrue);
    expect(find.widgetWithText(FilledButton, 'AI 判分'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practice-ai-toggle-subj1')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '手动评分'), findsOneWidget);
  });

  testWidgets('做题过程中补齐 AI 配置后 AI 判分立即可用', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryAiSecretStore();
    final configStore = AiCloudConfigStore(db);
    final client = _FakeAiClient('{"score": 8, "feedback": "不错"}');
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceStoreProvider.overrideWithValue(store),
          aiSecretStoreProvider.overrideWithValue(secrets),
          aiCloudConfigStoreProvider.overrideWithValue(configStore),
        ],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: PracticeSessionPage(
            bankId: 'b1',
            questionIds: const ['subj1'],
            aiClientFactory: ({
              required String baseUrl,
              required Duration timeout,
            }) =>
                client,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '我的答案');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'AI 判分'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未填写云端 AI API Key'), findsOneWidget);
    expect(find.text('去设置 · AI'), findsOneWidget);

    await secrets.saveApiKey('sk-test');
    await configStore.save(
      const AiCloudConfig(
        enabled: true,
        provider: AiProvider.deepseek,
        model: 'deepseek-flash',
        baseUrl: 'https://api.deepseek.com/v1',
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'AI 判分'));
    await tester.pumpAndSettle();
    expect(find.text('评分结果'), findsOneWidget);
    expect(find.textContaining('8.0 / 10.0'), findsOneWidget);
    final data = await store.load();
    final stats = data.statsFor('b1', 'subj1');
    expect(stats.subjectiveAttempts, 1);
    expect(stats.lastSubjectiveSource, 'ai');
    expect(stats.subjectiveWrongInBook, isFalse);
    expect(
      isLowScoreWrongQuestion(_bank.questionById('subj1')!, stats),
      isFalse,
    );
  });
}
