import 'dart:math' as math;

import 'templates.dart';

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
  choice('choice', '选择'),

  /// 自定义模板卡（v3.1）。
  ///
  /// 渲染完全由 fields_json 里存下的**模板快照**决定，不靠这个枚举。
  /// 它存在只是为了：调度/统计/备份里有一个明确类型，且旧版本遇到它时
  /// 能走降级路径而不是崩溃。
  custom('custom', '自定义');

  const NoteModelType(this.wire, this.label);

  final String wire;
  final String label;

  /// 解析存储里的类型字符串。
  ///
  /// **未知值不再抛异常**：备份恢复、同步、以及「旧版本读到新版本的数据」
  /// 都会遇到不认识的类型，抛异常等于整库打不开（一条卡就能让列表崩）。
  /// 降级成 [custom]，由 fields_json 里的模板快照决定怎么渲染；
  /// 连快照都没有时，渲染层会退化成「显示所有文本字段」。
  static NoteModelType fromWire(String wire) => switch (wire) {
    'basic' => NoteModelType.basic,
    'cloze' => NoteModelType.cloze,
    'choice' => NoteModelType.choice,
    _ => NoteModelType.custom,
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
  List<String> get options =>
      ((fields['options'] as List?) ?? const []).cast<String>();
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
    this.templateSnapshot,
    this.templateValues = const {},
    this.buriedUntil,
    this.leech = false,
    this.suspended = false,
    this.starred = false,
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

  /// 自定义模板卡自带的模板快照（v3.1）。
  ///
  /// 渲染只看它，**不查模板表**：模板被改或删了，这张卡照样显示得出。
  final CardTemplate? templateSnapshot;

  /// 快照里各字段的值（字段 key → 文本）。
  final Map<String, String> templateValues;

  /// 第一个**图片**字段的引用（没有则 null），卡库封面用。
  String? get firstImageValue {
    final snap = templateSnapshot;
    if (snap == null) return null;
    for (final field in snap.fields) {
      if (field.type != FieldType.image) continue;
      final v = templateValues[field.key] ?? '';
      if (v.trim().isNotEmpty) return v;
    }
    return null;
  }

  /// 第一个非空字段的值，列表页/预览用。
  String get firstTemplateValue {
    final snap = templateSnapshot;
    if (snap == null) return '';
    for (final field in snap.fields) {
      final v = templateValues[field.key] ?? '';
      if (v.trim().isNotEmpty) return v;
    }
    return '';
  }

  bool get isChoice => modelType == NoteModelType.choice;

  /// 埋藏到本地次日 0 点（附录 G）；过期由取卡条件自动解除。
  final DateTime? buriedUntil;

  /// 已触发 leech 阈值（永久标记）。
  final bool leech;

  /// 被挂起（leech 动作，或手动挂起）。
  final bool suspended;

  /// 已收藏（v3.8 契约 §2.16）。
  ///
  /// 纯标记，不参与调度：收藏的卡照常到期、照常出队。
  final bool starred;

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
  /// v3.3：[deckIds] 非空时按**多科目**取卡（父科目含子科目，契约 §2.13）；
  /// 省略则只取 [deckId] 一科。
  Future<List<CardItem>> listCards({
    required int deckId,
    List<int>? deckIds,
    String query = '',
    List<String> tags = const [],
  });

  /// 当前科目出现过的全部标签（排序去重）。
  Future<List<String>> availableTags(int deckId, {List<int>? deckIds});

  Future<CardItem?> findCard(int cardId);

  /// 当前科目里已存在笔记的去重键集合（导入/草稿入库时判重用）。
  Future<Set<String>> existingDedupeKeys(int deckId, {List<int>? deckIds});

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

  /// 按自定义模板建卡（v3.1）。
  ///
  /// [fields] 是模板字段 key → 文本值；**模板快照会一起存进 fields_json**，
  /// 这样模板后来被改或被删，这张卡仍然渲染得出来——
  /// 否则「删模板」就等于删数据。
  Future<int> createTemplateCard({
    required int deckId,
    required CardTemplate template,
    required Map<String, String> fields,
    List<String> tags = const [],
    String source = 'manual',
  });

  /// 更新自定义模板卡的内容与模板快照。
  Future<void> updateTemplateCard({
    required int cardId,
    required CardTemplate template,
    required Map<String, String> fields,
    List<String> tags = const [],
  });

  /// 有多少张卡在用这个模板（删除前要拦）。
  ///
  /// 按**模板名**统计：卡片存的是快照，模板本身在 app_settings 里，
  /// 没有外键可依。
  Future<int> countCardsUsingTemplate(String templateName);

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

  /// 收藏 / 取消收藏（v3.8 契约 §2.16）。
  ///
  /// 纯标记，**不碰 due / state / 计数**：收藏不是「保留它别到期」，
  /// 只是给它一个能找到回来的入口。返回写入后的状态。
  Future<bool> toggleStar(int cardId);

  Future<CardStats> stats({
    required int deckId,
    required DateTime now,
    List<int>? deckIds,
  });
}

class MoveNoteError implements Exception {
  const MoveNoteError(this.message);

  final String message;

  @override
  String toString() => message;
}
