import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/ai_client.dart';
import 'package:paper_space/features/practice/practice_ai_answer.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_question_text.dart';
import 'package:paper_space/features/practice/practice_repository.dart';
import 'package:paper_space/features/practice/practice_sqlite_store.dart';
import 'package:paper_space/features/practice/practice_store.dart';

class _FakeAiClient implements AiClient {
  _FakeAiClient(this.reply);
  final String reply;
  AiChatRequest? lastRequest;
  String? lastApiKey;

  @override
  Future<String> complete(
    AiChatRequest request, {
    required String apiKey,
  }) async {
    lastRequest = request;
    lastApiKey = apiKey;
    return reply;
  }

  @override
  void cancel() {}
}

const _choice = PracticeQuestion(
  id: 'q1',
  chapter: '第一章',
  type: PracticeQuestionType.single,
  stem: '1+1=?',
  options: ['1', '2', '3'],
  correctOptions: [1],
  explanation: '基础题',
);

void main() {
  test('解析 JSON 回答与 markdown 代码块', () {
    final answer = parsePracticeAiAnswer(
      '```json\n{"answer": "B", "explanation": "1+1=2"}\n```',
    );
    expect(answer.answer, 'B');
    expect(answer.explanation, '1+1=2');
  });

  test('非 JSON 回复按纯文本答案展示，空回复报错', () {
    final answer = parsePracticeAiAnswer('答案是 B，因为 1+1=2。');
    expect(answer.answer, contains('答案是 B'));
    expect(answer.explanation, isEmpty);
    expect(
      () => parsePracticeAiAnswer('   '),
      throwsA(isA<PracticeAiAnswerException>()),
    );
  });

  test('请求包含题干和选项，不泄露正确选项与解析', () async {
    final client = _FakeAiClient('{"answer":"B","explanation":"1+1=2"}');
    final answer = await const PracticeAiAnswerer().answer(
      question: _choice,
      client: client,
      apiKey: 'sk-test',
      model: 'deepseek-flash',
      reasoningEffort: 'low',
    );
    expect(answer.answer, 'B');
    final request = client.lastRequest!;
    expect(request.userMessage, contains('1+1=?'));
    expect(request.userMessage, contains('B. 2'));
    expect(request.userMessage, isNot(contains('正确选项')));
    expect(request.userMessage, isNot(contains('基础题')));
    expect(request.model, 'deepseek-flash');
    expect(request.reasoningEffort, 'low');
    expect(client.lastApiKey, 'sk-test');
  });

  test('选项随机后 AI 答案字母映射到当前显示顺序', () {
    // 显示顺序为：原始 B -> 显示 A，原始 A -> 显示 B，原始 C -> 显示 C。
    expect(
      practiceAiAnswerDisplayAnswer(_choice, 'B', optionOrder: const [1, 0, 2]),
      'A',
    );
    expect(
      practiceAiAnswerDisplayAnswer(
        _choice,
        'A,C',
        optionOrder: const [1, 0, 2],
      ),
      'B,C',
    );
  });

  test('缓存匹配要求服务地址一致，切换 Base URL 后失效', () {
    const entry = PracticeAiAnswer(
      answer: 'B',
      explanation: '',
      questionFingerprint: 'fp',
      model: 'deepseek-flash',
      baseUrl: 'https://api.deepseek.com/v1',
      reasoningEffort: 'low',
    );
    expect(
      entry.matches(
        questionFingerprint: 'fp',
        model: 'deepseek-flash',
        baseUrl: 'https://api.deepseek.com/v1',
        reasoningEffort: 'low',
      ),
      isTrue,
    );
    expect(
      entry.matches(
        questionFingerprint: 'fp',
        model: 'deepseek-flash',
        baseUrl: 'https://custom.example/v1',
        reasoningEffort: 'low',
      ),
      isFalse,
    );
  });

  test('超长 AI 回复会被截断后再展示和缓存', () {
    final longAnswer = 'a' * (practiceAiAnswerMaxAnswerChars + 20);
    final longExplanation = 'b' * (practiceAiAnswerMaxExplanationChars + 20);
    final answer = parsePracticeAiAnswer(
      '{"answer":"$longAnswer","explanation":"$longExplanation"}',
    );
    expect(answer.answer.length, practiceAiAnswerMaxAnswerChars + 1);
    expect(answer.answer.endsWith('…'), isTrue);
    expect(answer.explanation.length, practiceAiAnswerMaxExplanationChars + 1);
    expect(answer.explanation.endsWith('…'), isTrue);
  });

  test('复制本题支持随机选项顺序与判断题默认选项', () {
    final shuffled = practiceQuestionCopyText(
      _choice,
      optionOrder: const [1, 0, 2],
    );
    expect(shuffled, contains('A. 2'));
    expect(shuffled, contains('B. 1'));
    expect(shuffled, contains('C. 3'));
    expect(shuffled, isNot(contains('基础题')));

    final judgeCopy = practiceQuestionCopyText(
      _choice.copyWith(
        type: PracticeQuestionType.judge,
        options: const [],
        stem: '地球是圆的',
      ),
    );
    expect(judgeCopy, contains('A. 正确'));
    expect(judgeCopy, contains('B. 错误'));
  });

  test('题目内容变化使指纹失效，图片不参与指纹', () {
    final base = practiceAiAnswerQuestionFingerprint(_choice);
    final changed = practiceAiAnswerQuestionFingerprint(
      _choice.copyWith(stem: '2+2=?'),
    );
    expect(changed, isNot(base));
    final withImage = practiceAiAnswerQuestionFingerprint(
      _choice.copyWith(images: const ['data:image/png;base64,AAAA']),
    );
    expect(withImage, base);
  });

  test('复制本题只包含题干、选项和章节，不含答案解析', () {
    final text = practiceQuestionCopyText(_choice, number: 2);
    expect(text, contains('第 2 题'));
    expect(text, contains('1+1=?'));
    expect(text, contains('A. 1'));
    expect(text, contains('B. 2'));
    expect(text, isNot(contains('基础题')));
    expect(text, isNot(contains('correct')));
  });

  test('缓存按创建时间裁剪', () {
    final cache = {
      for (var i = 0; i < 4; i++)
        'k$i': PracticeAiAnswer(answer: '$i', explanation: '', createdAt: i),
    };
    final pruned = prunePracticeAiAnswerCache(cache, maxEntries: 2);
    expect(pruned.keys.toSet(), {'k2', 'k3'});
  });

  test('本地缓存跨 DriftPracticeStore 实例读写', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final store = DriftPracticeStore(db, legacyStore: MemoryPracticeStore());
    await store.saveAiAnswers({
      'b1::q1': PracticeAiAnswer(
        answer: 'B',
        explanation: '1+1=2',
        questionFingerprint: 'fp',
        model: 'deepseek-flash',
        baseUrl: 'https://api.deepseek.com/v1',
        reasoningEffort: 'low',
        createdAt: 123,
      ),
    });
    final reopened = DriftPracticeStore(db, legacyStore: MemoryPracticeStore());
    final loaded = await reopened.loadAiAnswers();
    final entry = loaded['b1::q1']!;
    expect(entry.answer, 'B');
    expect(entry.explanation, '1+1=2');
    expect(entry.questionFingerprint, 'fp');
    expect(entry.model, 'deepseek-flash');
    expect(entry.baseUrl, 'https://api.deepseek.com/v1');
    expect(entry.reasoningEffort, 'low');
    expect(entry.createdAt, 123);
  });

  test('FilePracticeStore 缓存读写使用原子替换', () async {
    final dir = await Directory.systemTemp.createTemp('practice_ai_cache_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = FilePracticeStore(directoryProvider: () async => dir);
    await store.saveAiAnswers({
      'b1::q1': const PracticeAiAnswer(answer: 'B', explanation: '1+1=2'),
    });
    final loaded = await store.loadAiAnswers();
    expect(loaded['b1::q1']!.answer, 'B');
    expect(
      await File('${dir.path}/practice_ai_answers_v1.json.tmp').exists(),
      isFalse,
    );
  });

  test('删除题库清理对应缓存，恢复备份清空全部缓存', () async {
    final data = PracticeData(
      banks: [
        const PracticeBank(
          id: 'b1',
          title: 'B1',
          source: '',
          createdAt: 0,
          questions: [_choice],
        ),
        PracticeBank(
          id: 'b2',
          title: 'B2',
          source: '',
          createdAt: 0,
          questions: [_choice.copyWith(id: 'q2')],
        ),
      ],
    );
    final store = MemoryPracticeStore(data);
    final repo = PracticeRepository(store);
    await store.saveAiAnswers({
      'b1::q1': const PracticeAiAnswer(answer: 'B', explanation: ''),
      'b2::q2': const PracticeAiAnswer(answer: 'A', explanation: ''),
    });
    await repo.deleteBank('b1');
    var cache = await store.loadAiAnswers();
    expect(cache.containsKey('b1::q1'), isFalse);
    expect(cache.containsKey('b2::q2'), isTrue);

    await repo.saveAiAnswer(
      'b2::q3',
      const PracticeAiAnswer(answer: 'C', explanation: ''),
    );
    cache = await store.loadAiAnswers();
    expect(cache['b2::q2']!.answer, 'A');
    expect(cache['b2::q3']!.answer, 'C');

    await repo.restoreBackup(data);
    expect(await store.loadAiAnswers(), isEmpty);
  });
}
