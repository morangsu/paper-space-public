import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/cards/templates.dart';
import 'package:paper_space/features/tts/tts_text.dart';

CardItem _card({
  required NoteModelType modelType,
  String front = '',
  String back = '',
  String clozeText = '',
  int ord = 0,
  String question = '',
  List<String> options = const [],
  int answer = 0,
  CardTemplate? template,
  Map<String, String> values = const {},
}) => CardItem(
  id: 1,
  noteId: 1,
  deckId: 1,
  ord: ord,
  modelType: modelType,
  front: front,
  back: back,
  tags: const [],
  state: CardState.newCard,
  stepIdx: 0,
  stability: 0,
  difficulty: 0,
  due: DateTime.now(),
  lastReview: null,
  reps: 0,
  lapses: 0,
  clozeText: clozeText,
  choiceQuestion: question,
  choiceOptions: options,
  choiceAnswer: answer,
  templateSnapshot: template,
  templateValues: values,
);

void main() {
  test('basic 正反面取文本', () {
    final card = _card(
      modelType: NoteModelType.basic,
      front: 'hello',
      back: 'world',
    );
    expect(ttsTextForCard(card, answer: false), 'hello');
    expect(ttsTextForCard(card, answer: true), 'world');
  });

  test('cloze 未揭示读空白，揭示后读完整文本', () {
    final card = _card(
      modelType: NoteModelType.cloze,
      clozeText: 'I eat {{c1::apple}} today.',
      ord: 1,
    );
    expect(ttsTextForCard(card, answer: false), 'I eat 空白 today.');
    expect(ttsTextForCard(card, answer: true), 'I eat apple today.');
  });

  test('choice 读题干，回答后读正确选项', () {
    final card = _card(
      modelType: NoteModelType.choice,
      question: '选哪个？',
      options: const ['A 选项', 'B 选项'],
      answer: 1,
    );
    expect(ttsTextForCard(card, answer: false), '选哪个？');
    expect(ttsTextForCard(card, answer: true), 'B 选项');
  });

  test('custom 只读文本字段，跳过图片和音频', () {
    const template = CardTemplate(
      id: 1,
      name: '模板',
      builtin: false,
      fields: [
        TemplateField(key: 'word', label: '单词'),
        TemplateField(key: 'pic', label: '图', type: FieldType.image),
        TemplateField(key: 'sound', label: '音', type: FieldType.audio),
        TemplateField(key: 'meaning', label: '释义'),
      ],
    );
    final card = _card(
      modelType: NoteModelType.custom,
      template: template,
      values: const {
        'word': 'apple',
        'pic': 'media:a.png',
        'sound': 'media:a.mp3',
        'meaning': '苹果',
      },
    );
    expect(ttsTextForCard(card, answer: false), 'apple，苹果');
  });

  test('normalize 去 HTML、LaTeX、代码块和链接，保留中文', () {
    final text = normalizeTtsText(
      r'<b>你好</b>，这是 \(x^2\) 和 <code>code</code> 以及 https://example.com',
    );
    expect(text, contains('你好'));
    expect(text, contains('公式'));
    expect(text, isNot(contains('<b>')));
    expect(text, isNot(contains('https://')));
    expect(text, isNot(contains('x^2')));
  });
}
