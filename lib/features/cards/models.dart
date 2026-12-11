import 'dart:math' as math;

/// 卡片与笔记的 domain 实体（§5 表结构的强类型映射）。

enum CardState {
  newCard(0, '新卡'),
  learning(1, '学习中'),
  review(2, '复习'),
  relearning(3, '重学');

  const CardState(this.value, this.label);

  final int value;
  final String label;

  static CardState fromValue(int value) => switch (value) {
    0 => CardState.newCard,
    1 => CardState.learning,
    2 => CardState.review,
    3 => CardState.relearning,
    _ => throw ArgumentError('未知卡片状态：$value'),
  };

  bool get isNew => this == CardState.newCard;
}

enum NoteModelType {
  basic('basic', '正反面'),
  cloze('cloze', '填空'),
  choice('choice', '选择');

  const NoteModelType(this.wire, this.label);

  final String wire;
  final String label;

  static NoteModelType fromWire(String wire) => switch (wire) {
    'basic' => NoteModelType.basic,
    'cloze' => NoteModelType.cloze,
    'choice' => NoteModelType.choice,
    _ => throw ArgumentError('未知卡片类型：$wire'),
  };
}

/// 笔记：原始内容（一个 note 派生 1..n 张 card）。V1 只启用 basic。
class Note {
  const Note({
    required this.id,
    required this.deckId,
    required this.modelType,
    required this.fields,
    required this.tags,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int deckId;
  final NoteModelType modelType;
  final Map<String, dynamic> fields;
  final List<String> tags;
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get front => (fields['front'] as String?) ?? '';
  String get back => (fields['back'] as String?) ?? '';
}

/// 卡片：FSRS 状态载体；UI 需要的内容从 note 冗余带上，避免每张卡再查一次。
class CardItem {
  const CardItem({
    required this.id,
    required this.noteId,
    required this.deckId,
    required this.ord,
    required this.modelType,
    required this.front,
    required this.back,
    required this.tags,
    required this.state,
    required this.stepIdx,
    required this.stability,
    required this.difficulty,
    required this.due,
    required this.lastReview,
    required this.reps,
    required this.lapses,
  });

  final int id;
  final int noteId;
  final int deckId;
  final int ord;
  final NoteModelType modelType;
  final String front;
  final String back;
  final List<String> tags;
  final CardState state;
  final int stepIdx;
  final double stability;
  final double difficulty;
  final DateTime due;
  final DateTime? lastReview;
  final int reps;
  final int lapses;

  bool get isDue => !due.isAfter(DateTime.now().toUtc());

  /// 可提取性 R(t,S) = (1 + FACTOR·t/S)^DECAY，仅用于展示，不参与调度。
  double get retrievability {
    if (lastReview == null || stability <= 0) return 0;
    final elapsed = DateTime.now().toUtc().difference(lastReview!).inDays;
    return retrievabilityFor(elapsed, stability);
  }

  static const double decay = -0.2;
  static final double factor = math.pow(0.9, 1 / decay).toDouble() - 1;

  static double retrievabilityFor(int elapsedDays, double stability) {
    if (stability <= 0) return 0;
    return math.pow(1 + factor * elapsedDays / stability, decay).toDouble();
  }
}

class CardStats {
  const CardStats({
    required this.total,
    required this.due,
    required this.newCards,
    required this.learning,
  });

  final int total;
  final int due;
  final int newCards;
  final int learning;
}

abstract interface class CardRepository {
  /// [tags] 为「与」语义：卡片需同时带有全部选中标签。
  Future<List<CardItem>> listCards({required int deckId, String query = '', List<String> tags = const []});

  /// 当前科目出现过的全部标签（排序去重）。
  Future<List<String>> availableTags(int deckId);

  Future<CardItem?> findCard(int cardId);

  Future<int> createBasicCard({
    required int deckId,
    required String front,
    required String back,
    List<String> tags = const [],
    String source = 'manual',
  });

  Future<void> updateBasicCard({
    required int cardId,
    required String front,
    required String back,
    List<String> tags = const [],
  });

  Future<void> softDeleteCard(int cardId);

  Future<CardStats> stats({required int deckId, required DateTime now});
}
