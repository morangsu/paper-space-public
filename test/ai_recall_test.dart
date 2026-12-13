import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/ai_recall.dart';
import 'package:paper_space/features/cards/models.dart';

CardItem _card({
  required int id,
  String front = '正面',
  String back = '背面',
  List<String> tags = const [],
  NoteModelType type = NoteModelType.basic,
  String choiceQuestion = '',
  String clozeText = '',
}) => CardItem(
  id: id,
  noteId: id,
  deckId: 1,
  ord: 0,
  modelType: type,
  front: front,
  back: back,
  tags: tags,
  state: CardState.review,
  stepIdx: 0,
  stability: 1,
  difficulty: 5,
  due: DateTime.now(),
  lastReview: null,
  reps: 0,
  lapses: 0,
  choiceQuestion: choiceQuestion,
  clozeText: clozeText,
);

/// 只实现召回用到的两个方法的假仓库。
class _FakeCards implements CardRepository {
  _FakeCards(this.byId, {this.hits = const []});

  final Map<int, CardItem> byId;
  final List<CardItem> hits;

  @override
  Future<CardItem?> findCard(int cardId) async => byId[cardId];

  @override
  Future<List<CardItem>> listCards({
    required int deckId,
    String query = '',
    List<String> tags = const [],
  }) async => hits;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('带进来的卡无条件召回，不看关键词', () async {
    final cards = {
      1: _card(id: 1, front: '线粒体', back: '供能细胞器'),
    };
    final service = AiRecallService(_FakeCards(cards));
    final out = await service.recall(
      deckId: 1,
      query: '',
      pinnedCardIds: [1],
    );
    expect(out, hasLength(1));
    expect(out.first.cardId, 1);
    expect(out.first.line, contains('线粒体'));
  });

  test('没有 pin 且查询为空时不召回任何卡', () async {
    final service = AiRecallService(
      _FakeCards({}, hits: [_card(id: 9)]),
    );
    expect(await service.recall(deckId: 1, query: '   '), isEmpty);
  });

  test('没有当前科目时不做关键词召回', () async {
    final service = AiRecallService(
      _FakeCards({}, hits: [_card(id: 9)]),
    );
    expect(await service.recall(deckId: 0, query: '细胞'), isEmpty);
  });

  test('关键词命中按仓库顺序进召回，且不超过 limit', () async {
    final service = AiRecallService(
      _FakeCards({}, hits: [for (var i = 1; i <= 8; i++) _card(id: i)]),
    );
    final out = await service.recall(deckId: 1, query: '细胞', limit: 3);
    expect(out, hasLength(3));
    expect(out.map((r) => r.cardId), [1, 2, 3]);
  });

  test('pin 与关键词命中重复时不重复带上', () async {
    final card = _card(id: 5);
    final service = AiRecallService(_FakeCards({5: card}, hits: [card]));
    final out = await service.recall(
      deckId: 1,
      query: '细胞',
      pinnedCardIds: [5],
    );
    expect(out, hasLength(1));
  });

  test('渲染成一行 Q/A，并带上标签', () {
    final line = AiRecallService.render(
      _card(id: 1, front: '线粒体', back: '供能', tags: ['细胞', '基础']),
    );
    expect(line, contains('Q：线粒体'));
    expect(line, contains('A：供能'));
    expect(line, contains('细胞'));
  });

  test('超长背面被截断，避免吃光召回预算', () {
    final long = 'A' * 500;
    final line = AiRecallService.render(_card(id: 1, front: 'Q', back: long));
    expect(line.length, lessThan(260));
    expect(line, endsWith('…'));
  });

  test('选择题没有 front 时回落到题干', () {
    final line = AiRecallService.render(
      _card(
        id: 1,
        front: '',
        back: 'B',
        type: NoteModelType.choice,
        choiceQuestion: '哪个是供能细胞器？',
      ),
    );
    expect(line, contains('哪个是供能细胞器'));
  });
}