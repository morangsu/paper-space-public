import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/cards/templates.dart';
import 'package:paper_space/features/review/review_input_mode.dart';

CardItem _card({
  int id = 1,
  int ord = 0,
  NoteModelType type = NoteModelType.basic,
  String front = '',
  String back = '',
  String clozeText = '',
  String choiceQuestion = '',
  List<String> choiceOptions = const [],
  int choiceAnswer = 0,
  CardTemplate? template,
  Map<String, String> values = const {},
}) => CardItem(
  id: id,
  noteId: 1,
  deckId: 1,
  ord: ord,
  modelType: type,
  front: front,
  back: back,
  tags: const [],
  state: CardState.newCard,
  stepIdx: 0,
  stability: 0,
  difficulty: 0,
  due: DateTime.utc(2026, 12, 19),
  lastReview: null,
  reps: 0,
  lapses: 0,
  clozeText: clozeText,
  choiceQuestion: choiceQuestion,
  choiceOptions: choiceOptions,
  choiceAnswer: choiceAnswer,
  templateSnapshot: template,
  templateValues: values,
);

void main() {
  test('正反面卡：题面是正面，答案是反面，听写朗读反面', () {
    final card = _card(front: '苹果', back: 'apple');
    final content = dictationForCard(card)!;
    expect(content.prompt, '苹果');
    expect(content.answer, 'apple');
    expect(content.speechText, 'apple');
    expect(content.answerLabel, '反面答案');
  });

  test('填空卡：答案是目标空，听写朗读完整句子', () {
    final card = _card(
      type: NoteModelType.cloze,
      ord: 1,
      clozeText: '{{c1::Paris}} is in {{c2::France}}',
    );
    final content = dictationForCard(card)!;
    expect(content.answer, 'Paris');
    expect(content.prompt, contains('____'));
    expect(content.prompt, contains('France'));
    expect(content.speechText, 'Paris is in France');
    expect(content.answerLabel, '空白');
  });

  test('选择题：题面只给题干，答案是正确选项，选项不进入题面', () {
    final card = _card(
      type: NoteModelType.choice,
      choiceQuestion: '中国的首都是？',
      choiceOptions: const ['上海', '北京', '广州'],
      choiceAnswer: 1,
    );
    final content = dictationForCard(card)!;
    expect(content.prompt, '中国的首都是？');
    expect(content.answer, '北京');
    expect(content.speechText, '北京');
    expect(content.prompt, isNot(contains('上海')));
  });

  test('自定义卡：答案是最后一个文本字段，其余文本作为题面', () {
    const template = CardTemplate(
      id: 1,
      name: '三字段',
      builtin: false,
      fields: [
        TemplateField(key: 'word', label: '单词'),
        TemplateField(key: 'meaning', label: '释义'),
        TemplateField(key: 'example', label: '例句'),
      ],
    );
    final card = _card(
      type: NoteModelType.custom,
      template: template,
      values: const {
        'word': 'apple',
        'meaning': '苹果',
        'example': 'I ate an apple.',
      },
    );
    final content = dictationForCard(card)!;
    expect(content.prompt, 'apple\n苹果');
    expect(content.answer, 'I ate an apple.');
    expect(content.speechText, 'I ate an apple.');
  });

  test('没有文字答案的卡返回 null，交给普通模式', () {
    expect(dictationForCard(_card(front: '题面', back: '  ')), isNull);
    expect(
      dictationForCard(
        _card(type: NoteModelType.choice, choiceOptions: const []),
      ),
      isNull,
    );
    expect(
      dictationForCard(
        _card(
          type: NoteModelType.custom,
          template: const CardTemplate(
            id: 2,
            name: '图片',
            builtin: false,
            fields: [
              TemplateField(key: 'pic', label: '图', type: FieldType.image),
            ],
          ),
          values: const {'pic': 'media:abc'},
        ),
      ),
      isNull,
    );
    expect(
      dictationForCard(
        _card(
          type: NoteModelType.custom,
          template: const CardTemplate(
            id: 3,
            name: '图文',
            builtin: false,
            fields: [
              TemplateField(key: 'pic', label: '图', type: FieldType.image),
              TemplateField(key: 'answer', label: '答案'),
            ],
          ),
          values: const {'pic': 'media:abc', 'answer': '文字答案'},
        ),
      ),
      isNull,
      reason: '含图片的自定义卡无法确认图片是题面还是答案，退回普通模式',
    );
  });

  test('答案比对忽略大小写、全半角、空白与常见标点', () {
    expect(dictationMatches('  ＡＢＣ。 ', 'abc'), isTrue);
    expect(dictationMatches('hello   world', 'Hello world!'), isTrue);
    expect(dictationMatches('<b>苹果</b>', '苹果'), isTrue);
    expect(dictationMatches('苹果', '香蕉'), isFalse);
    expect(dictationMatches('   ', '苹果'), isFalse);
    expect(dictationMatches('3.14', '314'), isFalse);
    expect(dictationMatches('3.14。', '3.14'), isTrue);
  });

  test('未知模式回退普通，输入模式枚举往返稳定', () {
    expect(ReviewInputMode.fromWire('nope'), ReviewInputMode.normal);
    expect(ReviewInputMode.fromWire('listening'), ReviewInputMode.listening);
    expect(ReviewInputMode.dictation.isDictation, isTrue);
    expect(ReviewInputMode.normal.usesAudio, isFalse);
  });
}
