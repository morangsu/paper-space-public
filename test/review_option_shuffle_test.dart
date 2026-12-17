import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/option_order.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/review/review_choice_options.dart';
import 'package:paper_space/features/review/review_chips.dart';

const _options = ['甲', '乙', '丙', '丁'];

CardItem _card({List<String> options = _options, int answer = 2}) => CardItem(
  id: 77,
  noteId: 7,
  deckId: 1,
  ord: 0,
  modelType: NoteModelType.choice,
  front: '选出丙',
  back: '',
  tags: const [],
  state: CardState.newCard,
  stepIdx: 0,
  stability: 0,
  difficulty: 0,
  due: DateTime.utc(2026, 12, 17),
  lastReview: null,
  reps: 0,
  lapses: 0,
  choiceQuestion: '选出丙',
  choiceOptions: options,
  choiceAnswer: answer,
);

Widget _wrap(Widget child) => MaterialApp(
  theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: child,
    ),
  ),
);

void main() {
  testWidgets('复习选项按会话种子稳定打乱，点击回调返回原始下标', (tester) async {
    final card = _card();
    final selected = <int>[];
    await tester.pumpWidget(
      _wrap(
        ReviewChoiceOptions(
          card: card,
          selectedOption: null,
          shuffleOptions: true,
          sessionSeed: 'session-1',
          onSelected: selected.add,
        ),
      ),
    );
    final expected = optionDisplayOrder(
      options: _options,
      seed: 'review:session-1:77',
      enabled: true,
    );
    final widgets = tester
        .widgetList<ReviewChoiceOption>(find.byType(ReviewChoiceOption))
        .toList();
    expect(widgets, hasLength(4));
    expect(widgets.map((w) => w.index), [0, 1, 2, 3]);
    expect(widgets.map((w) => w.label), [
      for (final i in expected) _options[i],
    ]);
    expect(widgets.every((w) => !w.answered), isTrue);

    await tester.tap(find.text(_options[expected.first]));
    await tester.pump();
    expect(selected, [expected.first]);
  });

  testWidgets('关闭随机时保持原始顺序', (tester) async {
    await tester.pumpWidget(
      _wrap(
        ReviewChoiceOptions(
          card: _card(),
          selectedOption: null,
          shuffleOptions: false,
          sessionSeed: 'session-1',
          onSelected: (_) {},
        ),
      ),
    );
    final widgets = tester
        .widgetList<ReviewChoiceOption>(find.byType(ReviewChoiceOption))
        .toList();
    expect(widgets.map((w) => w.label), _options);
  });

  testWidgets('语义依赖选项不随机', (tester) async {
    const options = ['以上都对', '甲', '乙'];
    await tester.pumpWidget(
      _wrap(
        ReviewChoiceOptions(
          card: _card(options: options, answer: 0),
          selectedOption: null,
          shuffleOptions: true,
          sessionSeed: 'session-1',
          onSelected: (_) {},
        ),
      ),
    );
    final widgets = tester
        .widgetList<ReviewChoiceOption>(find.byType(ReviewChoiceOption))
        .toList();
    expect(widgets.map((w) => w.label), options);
  });

  testWidgets('选中态按原始下标判定，字母按显示位置显示', (tester) async {
    final card = _card();
    final expected = optionDisplayOrder(
      options: _options,
      seed: 'review:session-1:77',
      enabled: true,
    );
    await tester.pumpWidget(
      _wrap(
        ReviewChoiceOptions(
          card: card,
          selectedOption: 2,
          shuffleOptions: true,
          sessionSeed: 'session-1',
          onSelected: null,
        ),
      ),
    );
    final widgets = tester
        .widgetList<ReviewChoiceOption>(find.byType(ReviewChoiceOption))
        .toList();
    final correct = widgets.firstWhere((w) => w.label == '丙');
    final displayIndex = expected.indexOf(2);
    expect(correct.index, displayIndex);
    expect(correct.answered, isTrue);
    expect(correct.selected, isTrue);
    expect(correct.correct, isTrue);
    expect(correct.wrongSelected, isFalse);
    expect(correct.onTap, isNull);
    expect(widgets.where((w) => w.correct), hasLength(1));
    expect(widgets.where((w) => w.wrongSelected), isEmpty);
  });
}
