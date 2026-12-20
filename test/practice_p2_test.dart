import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_browse.dart';
import 'package:paper_space/features/practice/practice_edit.dart';
import 'package:paper_space/features/practice/practice_export.dart';
import 'package:paper_space/features/practice/practice_import.dart';
import 'package:paper_space/features/practice/practice_models.dart';

PracticeQuestion _single(
  String id, {
  String chapter = '第一章',
  String stem = '1+1=?',
  List<String> options = const ['1', '2'],
  List<int> correct = const [1],
  String explanation = '',
}) => PracticeQuestion(
  id: id,
  chapter: chapter,
  type: PracticeQuestionType.single,
  stem: stem,
  options: options,
  correctOptions: correct,
  explanation: explanation,
);

PracticeQuestion _subjective(String id, {String reference = '参考'}) =>
    PracticeQuestion(
      id: id,
      chapter: '主观章',
      type: PracticeQuestionType.subjective,
      stem: '论述题',
      referenceAnswer: reference,
      scoringPoints: const ['要点一'],
      maxScore: 10,
    );

void main() {
  test('题库搜索命中题干、选项、解析、答案与题号，并支持章节/题型筛选', () {
    final bank = PracticeBank(
      id: 'b',
      title: '搜索测试',
      source: '',
      createdAt: 0,
      questions: [
        _single('q1', stem: 'Apple 的英文', explanation: '水果'),
        _single('q2', chapter: '第二章', stem: '2+2=?', options: const ['3', '4'], correct: const [1]),
        _subjective('q3', reference: 'AI 评分要点'),
      ],
    );
    expect(searchPracticeBank(bank, query: 'apple').map((h) => h.question.id), ['q1']);
    expect(searchPracticeBank(bank, query: '4').map((h) => h.question.id), ['q2']);
    expect(searchPracticeBank(bank, query: '水果').map((h) => h.question.id), ['q1']);
    expect(searchPracticeBank(bank, query: 'ai 评分').map((h) => h.question.id), ['q3']);
    expect(searchPracticeBank(bank, query: '2+2 4').map((h) => h.question.id), ['q2']);
    expect(searchPracticeBank(bank, chapter: '第二章').map((h) => h.question.id), ['q2']);
    expect(
      searchPracticeBank(bank, type: PracticeQuestionType.subjective)
          .map((h) => h.question.id),
      ['q3'],
    );
    final hit = searchPracticeBank(bank, locateNumber: 2).single;
    expect(hit.number, 2);
    expect(hit.question.id, 'q2');
    expect(searchPracticeBank(bank, query: '不存在的词'), isEmpty);
  });

  test('题号解析支持 12 / #12 / 第12题，越界与非法输入返回 null', () {
    expect(parsePracticeQuestionNumber('12', total: 20), 12);
    expect(parsePracticeQuestionNumber('#12', total: 20), 12);
    expect(parsePracticeQuestionNumber('＃12', total: 20), 12);
    expect(parsePracticeQuestionNumber('第12题', total: 20), 12);
    expect(parsePracticeQuestionNumber(' 7 ', total: 20), 7);
    expect(parsePracticeQuestionNumber('0', total: 20), isNull);
    expect(parsePracticeQuestionNumber('21', total: 20), isNull);
    expect(parsePracticeQuestionNumber('abc', total: 20), isNull);
    expect(parsePracticeQuestionNumber('', total: 20), isNull);
  });

  test('题目校验覆盖五种题型的合法与非法状态', () {
    expect(validatePracticeQuestion(_single('q1')), isNull);
    expect(validatePracticeQuestion(_subjective('s1')), isNull);
    expect(validatePracticeQuestion(_single('q1', options: const ['1'])), contains('2 个选项'));
    expect(validatePracticeQuestion(_single('q1', correct: const [])), contains('缺少正确答案'));
    expect(validatePracticeQuestion(_single('q1', correct: const [0, 1])), contains('只能有一个'));
    expect(validatePracticeQuestion(_single('q1', options: const ['1', ' '])), contains('选项内容为空'));
    final judgeMissing = const PracticeQuestion(
      id: 'j',
      chapter: 'c',
      type: PracticeQuestionType.judge,
      stem: '判断',
    );
    expect(validatePracticeQuestion(judgeMissing), contains('判断答案'));
    expect(validatePracticeQuestion(judgeMissing.copyWith(judgeAnswer: false)), isNull);
    final emptyFill = const PracticeQuestion(
      id: 'f',
      chapter: 'c',
      type: PracticeQuestionType.fill,
      stem: '填空',
    );
    expect(validatePracticeQuestion(emptyFill), contains('填空答案'));
    expect(
      validatePracticeQuestion(emptyFill.copyWith(blanks: const [['']])),
      contains('空的填空答案'),
    );
    expect(
      validatePracticeQuestion(emptyFill.copyWith(blanks: const [['a', 'b']])),
      isNull,
    );
    final noRef = _subjective('s1', reference: '').copyWith(scoringPoints: const []);
    expect(validatePracticeQuestion(noRef), contains('参考答案或评分要点'));
    expect(validatePracticeQuestion(_subjective('s1').copyWith(maxScore: 0)), contains('满分'));
  });

  test('批量修正：去除空白、统一切换章节、按标准化题干去重', () {
    final raw = const PracticeQuestion(
      id: ' q1 ',
      chapter: ' 第一章 ',
      type: PracticeQuestionType.single,
      stem: '  1 + 1 = ?  ',
      options: [' 1 ', ' 2 '],
      correctOptions: [1],
      explanation: ' 解析 ',
    );
    final result = PracticeImportResult(
      title: ' 题库 ',
      source: ' 来源 ',
      questions: [
        raw,
        raw.copyWith(id: 'q2', stem: '1 + 1 = ?'),
        raw.copyWith(id: 'q3', chapter: '  ', stem: '另一题'),
      ],
    );
    final trimmed = trimPracticeImport(result);
    expect(trimmed.title, '题库');
    expect(trimmed.questions.first.id, 'q1');
    expect(trimmed.questions.first.stem, '1 + 1 = ?');
    expect(trimmed.questions.first.options, ['1', '2']);
    expect(trimmed.questions.first.explanation, '解析');
    expect(trimmed.questions[2].chapter, '未分类');
    final deduped = dedupePracticeImportByStem(trimmed);
    expect(deduped.questions.map((q) => q.id), ['q1', 'q3']);
    final chapter = setPracticeImportChapter(deduped, ' 新章节 ');
    expect(chapter.questions.map((q) => q.chapter).toSet(), {'新章节'});
    expect(setPracticeImportChapter(deduped, '   ').questions.first.chapter, '未分类');
    final replaced = replacePracticeImportQuestion(trimmed, 0, _single('q9'));
    expect(replaced.questions.first.id, 'q9');
    expect(replacePracticeImportQuestion(trimmed, 99, _single('q9')), same(trimmed));
    final removed = removePracticeImportQuestion(trimmed, 1);
    expect(removed.questions.map((q) => q.id), ['q1', 'q3']);
    expect(removePracticeImportQuestion(trimmed, -1), same(trimmed));
  });

  test('打印版 HTML 转义文本、包含/隐藏答案解析与内嵌图片', () {
    final bank = PracticeBank(
      id: 'b',
      title: '期末 <模拟> & 测试',
      source: '老师题库',
      createdAt: 0,
      questions: [
        _single('q1', stem: '1 < 2 吗？', explanation: '显然成立 <b>'),
        _subjective('s1', reference: '主观参考答案'),
      ],
    );
    final paper = buildPracticePrintHtml(bank);
    expect(paper, contains('期末 &lt;模拟&gt; &amp; 测试'));
    expect(paper, contains('1 &lt; 2 吗？'));
    expect(paper, contains('A. 1'));
    expect(paper, contains('B. 2'));
    expect(paper, contains('作答：'));
    expect(paper, isNot(contains('答案：</span>')));
    expect(paper, isNot(contains('显然成立')));
    expect(paper, isNot(contains('主观参考答案')));
    final withAnswers = buildPracticePrintHtml(bank, includeAnswers: true);
    expect(withAnswers, contains('答案：</span>'));
    expect(withAnswers, contains('解析：</span>'));
    expect(withAnswers, contains('显然成立 &lt;b&gt;'));
    expect(withAnswers, contains('主观参考答案'));
    expect(withAnswers, contains('要点一'));
    final withImage = buildPracticePrintHtml(
      bank.copyWith(
        questions: [
          _single('q1').copyWith(images: const ['iVBORw0KGgo=']),
        ],
      ),
    );
    expect(withImage, contains('src="data:image/png;base64,iVBORw0KGgo="'));

    final injected = buildPracticePrintHtml(
      bank.copyWith(
        questions: [
          _single('q1').copyWith(
            images: const [
              'data:image/png;base64" onerror="alert(1),AAAA',
              'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=',
            ],
          ),
        ],
      ),
    );
    expect(injected, isNot(contains('onerror')));
    expect(injected, isNot(contains('svg+xml')));
  });
}
