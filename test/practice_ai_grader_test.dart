import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/ai_client.dart';
import 'package:paper_space/features/practice/practice_ai_grader.dart';
import 'package:paper_space/features/practice/practice_models.dart';

class _FakeAiClient implements AiClient {
  _FakeAiClient(this.reply);
  final String reply;
  AiChatRequest? lastRequest;
  String? lastApiKey;

  @override
  Future<String> complete(AiChatRequest request, {required String apiKey}) async {
    lastRequest = request;
    lastApiKey = apiKey;
    return reply;
  }

  @override
  void cancel() {}
}

const _subjective = PracticeQuestion(
  id: 's',
  chapter: 'c',
  type: PracticeQuestionType.subjective,
  stem: '论述题',
  referenceAnswer: '参考答案',
  scoringPoints: ['要点1', '要点2'],
  maxScore: 10,
);

void main() {
  test('解析纯 JSON 评分', () {
    final grade = parsePracticeSubjectiveGrade(
      '{"score": 7.5, "feedback": "覆盖要点1，要点2略简"}',
      maxScore: 10,
    );
    expect(grade.score, 7.5);
    expect(grade.maxScore, 10);
    expect(grade.scoreRate, 0.75);
    expect(grade.feedback, contains('要点1'));
  });

  test('解析 markdown 代码块和字符串分数并截断到上限', () {
    final grade = parsePracticeSubjectiveGrade(
      '```json\n{"score": "12", "feedback": "ok"}\n```',
      maxScore: 10,
    );
    expect(grade.score, 10);
    expect(grade.feedback, 'ok');
  });

  test('解析无法评分时抛 PracticeGradeException', () {
    expect(
      () => parsePracticeSubjectiveGrade('没有分数', maxScore: 10),
      throwsA(isA<PracticeGradeException>()),
    );
  });

  test('调用 AI 时带上题目、参考答案和要点', () async {
    final client = _FakeAiClient('{"score": 8, "feedback": "不错"}');
    final grade = await const PracticeAiGrader().grade(
      question: _subjective,
      answer: '我的答案',
      client: client,
      apiKey: 'sk-test',
      model: 'deepseek-flash',
    );
    expect(grade.score, 8);
    expect(grade.feedback, '不错');
    final request = client.lastRequest!;
    expect(request.plan.prompt, contains('JSON'));
    expect(request.userMessage, contains('我的答案'));
    expect(request.userMessage, contains('参考答案'));
    expect(request.userMessage, contains('要点1'));
    expect(client.lastApiKey, 'sk-test');
  });

  test('推理强度参数透传到请求', () async {
    final client = _FakeAiClient('{"score": 8, "feedback": "不错"}');
    await const PracticeAiGrader().grade(
      question: _subjective,
      answer: '我的答案',
      client: client,
      apiKey: 'sk-test',
      model: 'deepseek-flash',
      reasoningEffort: 'high',
    );
    expect(client.lastRequest!.reasoningEffort, 'high');
  });
}
