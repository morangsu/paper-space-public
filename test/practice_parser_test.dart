import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_import.dart';
import 'package:paper_space/features/practice/practice_models.dart';

void main() {
  test('解析五类题型、选项前缀和章节', () {
    final json = jsonEncode({
      'title': '期末题库',
      'source': '老师 PDF',
      'questions': [
        {
          'id': 'q1',
          'chapter': '第一章',
          'type': '单选题',
          'stem': '选 B',
          'options': ['A. 甲', 'B. 乙', 'C. 丙'],
          'answer': 'B',
          'explanation': '因为乙',
        },
        {
          'id': 'q2',
          'chapter': '第一章',
          'type': 'multiple',
          'stem': '选 A、C',
          'options': [
            {'key': 'A', 'text': '甲'},
            {'key': 'B', 'text': '乙'},
            {'key': 'C', 'text': '丙'},
          ],
          'answer': ['A', 'C'],
        },
        {
          'id': 'q3',
          'chapter': '第二章',
          'type': 'judge',
          'stem': '这是错的',
          'answer': '错误',
        },
        {
          'id': 'q4',
          'chapter': '第二章',
          'type': 'fill',
          'stem': '数据结构 ____',
          'answer': ['栈', 'stack'],
        },
        {
          'id': 'q5',
          'chapter': '第二章',
          'type': 'fill',
          'stem': 'A____ B____',
          'answers': [
            ['甲', 'jia'],
            ['乙'],
          ],
        },
        {
          'id': 'q6',
          'chapter': '第三章',
          'type': 'subjective',
          'stem': '论述题',
          'referenceAnswer': '参考答案',
          'scoringPoints': ['要点1', '要点2'],
          'maxScore': 12,
        },
        {
          'chapter': '第三章',
          'type': 'single',
          'stem': '自动生成 id',
          'options': ['是', '否'],
          'answer': 'A',
        },
      ],
    });
    final result = parsePracticeBankJson(json);
    expect(result.title, '期末题库');
    expect(result.source, '老师 PDF');
    expect(result.questions, hasLength(7));
    expect(result.chapterCount, 3);
    final q1 = result.questions[0];
    expect(q1.type, PracticeQuestionType.single);
    expect(q1.options, ['甲', '乙', '丙']);
    expect(q1.correctOptions, [1]);
    expect(q1.correctAnswerDisplay, 'B');
    final q2 = result.questions[1];
    expect(q2.type, PracticeQuestionType.multiple);
    expect(q2.correctOptions, [0, 2]);
    final q3 = result.questions[2];
    expect(q3.type, PracticeQuestionType.judge);
    expect(q3.judgeAnswer, isFalse);
    final q4 = result.questions[3];
    expect(q4.blanks, [['栈', 'stack']]);
    final q5 = result.questions[4];
    expect(q5.blanks, [['甲', 'jia'], ['乙']]);
    final q6 = result.questions[5];
    expect(q6.type, PracticeQuestionType.subjective);
    expect(q6.maxScore, 12);
    expect(q6.scoringPoints, ['要点1', '要点2']);
    expect(result.questions[6].id, 'q7');
  });

  test('重复 id 自动加后缀并提示', () {
    final json = jsonEncode({
      'title': '重复 id',
      'questions': [
        {'id': 'dup', 'chapter': 'c', 'type': 'judge', 'stem': 's1', 'answer': '对'},
        {'id': 'dup', 'chapter': 'c', 'type': 'judge', 'stem': 's2', 'answer': '错'},
      ],
    });
    final result = parsePracticeBankJson(json);
    expect(result.questions[0].id, 'dup');
    expect(result.questions[1].id, 'dup_2');
    expect(result.warnings.any((w) => w.contains('id 重复')), isTrue);
  });

  test('空题目、未知题型、选择题无答案会报错', () {
    expect(
      () => parsePracticeBankJson(jsonEncode({'questions': []})),
      throwsA(isA<PracticeImportException>()),
    );
    expect(
      () => parsePracticeBankJson(
        jsonEncode({
          'questions': [
            {'type': 'unknown', 'stem': 'x'},
          ],
        }),
      ),
      throwsA(isA<PracticeImportException>()),
    );
    expect(
      () => parsePracticeBankJson(
        jsonEncode({
          'questions': [
            {'type': 'single', 'stem': 'x', 'options': ['a', 'b']},
          ],
        }),
      ),
      throwsA(isA<PracticeImportException>()),
    );
  });

  test('无效图片给出提示但不阻断导入', () {
    final result = parsePracticeBankJson(
      jsonEncode({
        'questions': [
          {
            'type': 'judge',
            'stem': '图片题',
            'answer': '对',
            'images': ['not-an-image'],
          },
        ],
      }),
    );
    expect(result.questions.single.images, isEmpty);
    expect(result.warnings.any((w) => w.contains('图片')), isTrue);
  });

  test('图片 data URL 只接受常见栅格格式与合法 base64', () {
    final result = parsePracticeBankJson(
      jsonEncode({
        'questions': [
          {
            'type': 'judge',
            'stem': '图片题',
            'answer': '对',
            'images': [
              'data:image/png;base64,AAAA',
              'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=',
              'data:image/png;base64" onerror="alert(1),AAAA',
            ],
          },
        ],
      }),
    );
    expect(result.questions.single.images, ['data:image/png;base64,AAAA']);
    expect(result.warnings.where((w) => w.contains('图片')).length, 2);
  });

  test('内部 PracticeData JSON 往返', () {
    final bank = PracticeBank(
      id: 'b1',
      title: 't',
      source: 's',
      createdAt: 1,
      questions: const [
        PracticeQuestion(
          id: 'q',
          chapter: 'c',
          type: PracticeQuestionType.single,
          stem: 'stem',
          options: ['a', 'b'],
          correctOptions: [1],
        ),
      ],
    );
    final data = PracticeData(
      banks: [bank],
      stats: {
        statsKey('b1', 'q'): const PracticeQuestionStats(
          attempts: 2,
          correct: 1,
          wrong: 1,
          lastAnswer: 'A',
          lastCorrect: false,
        ),
      },
    );
    final restored = PracticeData.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(data.toJson())) as Map),
    );
    expect(restored.banks.single.title, 't');
    expect(restored.statsFor('b1', 'q').attempts, 2);
    expect(restored.statsFor('b1', 'q').wrong, 1);
  });
}
