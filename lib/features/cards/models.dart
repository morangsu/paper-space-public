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

  bool get isCloze => modelType == NoteModelType.cloze;

  /// 填空卡的原始文本（含 {{cN::...}} 标记）。
  String get text => (fields['text'] as String?) ?? '';

  bool get isChoice => modelType == NoteModelType.choice;

  /// 选择题的题干、选项与正确项下标（0 起）。
  String get question => (fields['question'] as String?) ?? '';
  List<String> get options => ((fields['options'] as List?) ?? const []).cast<String>();
  int get answer => (fields['answer'] as num?)?.toInt() ?? 0;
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
    this.clozeText = '',
    this.choiceQuestion = '',
    this.choiceOptions = const [],
    this.choiceAnswer = 0,
    this.buriedUntil,
    this.leech = false,
    this.suspended = false,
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

  /// 填空卡原始文本；basic 卡为空字符串。
  final String clozeText;

  /// 选择题内容；其他卡型为空/0。
  final String choiceQuestion;
  final List<String> choiceOptions;
  final int choiceAnswer;

  bool get isChoice => modelType == NoteModelType.choice;

  /// 埋藏到本地次日 0 点（附录 G）；过期由取卡条件自动解除。
  final DateTime? buriedUntil;

  /// 已触发 leech 阈值（永久标记）。
  final bool leech;

  /// 被挂起（leech 动作，或手动挂起）。
  final bool suspended;

  bool get isBuried {
    final until = buriedUntil;
    return until != null && until.isAfter(DateTime.now().toUtc());
  }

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

  /// 当前科目里已存在笔记的去重键集合（导入/草稿入库时判重用）。
  Future<Set<String>> existingDedupeKeys(int deckId);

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

  /// 创建一条填空笔记，按唯一 cN 派生多张卡片；返回第一张卡的 id。
  /// 文本非法（无挖空/嵌套/未闭合）时抛 [ClozeParseException]。
  Future<int> createClozeNote({
    required int deckId,
    required String text,
    List<String> tags = const [],
    String source = 'manual',
  });

  /// 按新文本重派生（附录 C）：ord 对得上的卡保留 FSRS 状态，多出的卡软删，
  /// 新增的卡若存在同 (note_id, ord) 的已软删行则复活该行，否则新建。
  Future<void> updateClozeNote({
    required int cardId,
    required String text,
    List<String> tags = const [],
  });

  /// 创建一条选择题笔记（一条 note 派生 1 张卡）；返回卡片 id。
  Future<int> createChoiceNote({
    required int deckId,
    required String question,
    required List<String> options,
    required int answer,
    List<String> tags = const [],
    String source = 'manual',
  });

  /// 更新选择题内容；仍是一条 note 一张卡，保留 FSRS 状态（不重派生）。
  Future<void> updateChoiceNote({
    required int cardId,
    required String question,
    required List<String> options,
    required int answer,
    List<String> tags = const [],
  });

  /// §5.5：移动整条 note（含其派生卡）到目标科目，notes/cards 的 deck_id 同事务更新。
  /// 目标科目缺失、内容重复、或有进行中的复习会话时抛 [MoveNoteError]；返回移动的卡片数。
  Future<int> moveNote({required int noteId, required int newDeckId});

  /// 把这条笔记的全部卡埋到本地次日 0 点；返回受影响行数。
  Future<int> buryNote({required int noteId});

  /// 解除埋藏（不影响 due 与 FSRS 状态）；返回受影响行数。
  Future<int> unburyNote({required int noteId});

  /// 取消挂起并清除 leech 标记。
  Future<void> clearLeech(int cardId);

  Future<CardStats> stats({required int deckId, required DateTime now});
}

class MoveNoteError implements Exception {
  const MoveNoteError(this.message);

  final String message;

  @override
  String toString() => message;
}
