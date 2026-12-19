import 'dart:convert';

import '../review/fsrs_parameters.dart';
import '../review/review_input_mode.dart';

/// leech 达到阈值后的动作（附录 G）。
enum LeechAction {
  suspend('suspend', '挂起卡片'),
  markOnly('mark', '只打标记');

  const LeechAction(this.wire, this.label);

  final String wire;
  final String label;

  static LeechAction fromWire(String? wire) => switch (wire) {
    'mark' => LeechAction.markOnly,
    _ => LeechAction.suspend,
  };
}

/// §5.7 typed DeckConfig：domain 只见强类型，非法配置在 data 层拒绝并回退默认值。
class DeckConfig {
  const DeckConfig({
    this.schemaVersion = currentSchemaVersion,
    this.fsrsVersion = '6',
    this.desiredRetention = 0.9,
    this.learningStepsMin = const [1, 10],
    this.relearnStepsMin = const [10],
    this.newPerDay = 20,
    this.reviewPerDay = 200,
    this.sessionCap = 20,
    this.autoBurySiblings = true,
    this.leechThreshold = 8,
    this.leechAction = LeechAction.suspend,
    this.fsrsParameters,
    this.reviewInputMode,
  });

  static const currentSchemaVersion = 3;

  static const defaults = DeckConfig();

  final int schemaVersion;
  final String fsrsVersion;
  final double desiredRetention;
  final List<int> learningStepsMin;
  final List<int> relearnStepsMin;
  final int newPerDay;
  final int reviewPerDay;
  final int sessionCap;

  /// V1.1（附录 G）：评分后自动把同笔记的兄弟卡埋到次日。
  final bool autoBurySiblings;

  /// 累计遗忘（lapses）达到该值标记 leech；0 = 关闭标记。
  final int leechThreshold;

  /// 达到阈值后的动作。
  final LeechAction leechAction;

  /// 可选自定义 FSRS-6 权重（21 个）；null = 使用 fsrs 包默认权重。
  ///
  /// 来自「导入权重」或实验性优化器，只影响本牌组（含子科目）。
  final List<double>? fsrsParameters;

  /// 复习输入模式；null = 跟随全局设置（设置 → 朗读与听写）。
  final ReviewInputMode? reviewInputMode;

  DeckConfig copyWith({
    String? fsrsVersion,
    double? desiredRetention,
    List<int>? learningStepsMin,
    List<int>? relearnStepsMin,
    int? newPerDay,
    int? reviewPerDay,
    int? sessionCap,
    bool? autoBurySiblings,
    int? leechThreshold,
    LeechAction? leechAction,
    List<double>? fsrsParameters,
    bool clearFsrsParameters = false,
    ReviewInputMode? reviewInputMode,
    bool clearReviewInputMode = false,
  }) => DeckConfig(
    schemaVersion: currentSchemaVersion,
    fsrsVersion: fsrsVersion ?? this.fsrsVersion,
    desiredRetention: desiredRetention ?? this.desiredRetention,
    learningStepsMin: learningStepsMin ?? this.learningStepsMin,
    relearnStepsMin: relearnStepsMin ?? this.relearnStepsMin,
    newPerDay: newPerDay ?? this.newPerDay,
    reviewPerDay: reviewPerDay ?? this.reviewPerDay,
    sessionCap: sessionCap ?? this.sessionCap,
    autoBurySiblings: autoBurySiblings ?? this.autoBurySiblings,
    leechThreshold: leechThreshold ?? this.leechThreshold,
    leechAction: leechAction ?? this.leechAction,
    fsrsParameters: clearFsrsParameters
        ? null
        : (fsrsParameters == null
              ? this.fsrsParameters
              : List<double>.unmodifiable(fsrsParameters)),
    reviewInputMode: clearReviewInputMode
        ? null
        : (reviewInputMode ?? this.reviewInputMode),
  );

  Map<String, dynamic> toJson() => {
    'schema_version': schemaVersion,
    'fsrs_version': fsrsVersion,
    'desired_retention': desiredRetention,
    'learning_steps_min': learningStepsMin,
    'relearn_steps_min': relearnStepsMin,
    'new_per_day': newPerDay,
    'review_per_day': reviewPerDay,
    'session_cap': sessionCap,
    'auto_bury_siblings': autoBurySiblings,
    'leech_threshold': leechThreshold,
    'leech_action': leechAction.wire,
    if (fsrsParameters != null) 'fsrs_parameters': fsrsParameters,
    if (reviewInputMode != null) 'review_input_mode': reviewInputMode!.wire,
  };

  /// 解析结果：非法时返回默认配置并带出人类可读的原因（§5.7：不让坏 JSON 进入 domain）。
  static ({DeckConfig config, List<String> problems}) parse(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw.trim() == '{}') {
      return (config: defaults, problems: const []);
    }
    final problems = <String>[];
    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return (config: defaults, problems: const ['config_json 不是对象']);
      }
      json = decoded;
    } on FormatException catch (e) {
      return (config: defaults, problems: ['config_json 解析失败：${e.message}']);
    }

    T? read<T>(String key) {
      final value = json[key];
      if (value is T) return value;
      if (value != null) problems.add('$key 类型错误');
      return null;
    }

    List<int>? readIntList(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! List) {
        problems.add('$key 类型错误');
        return null;
      }
      final out = <int>[];
      for (final item in value) {
        if (item is int && item >= 0) {
          out.add(item);
        } else {
          problems.add('$key 含非法值');
          return null;
        }
      }
      if (out.isEmpty) {
        problems.add('$key 不能为空');
        return null;
      }
      return out;
    }

    List<double>? readDoubleList(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! List) {
        problems.add('$key 类型错误');
        return null;
      }
      final out = <double>[];
      for (final item in value) {
        if (item is! num) {
          problems.add('$key 含非数字值');
          return null;
        }
        out.add(item.toDouble());
      }
      final error = validateFsrsParameters(out);
      if (error != null) {
        problems.add('$key 无效：$error');
        return null;
      }
      return List<double>.unmodifiable(out);
    }

    final schemaVersion = read<int>('schema_version') ?? currentSchemaVersion;
    final fsrsVersion = read<String>('fsrs_version') ?? defaults.fsrsVersion;
    if (schemaVersion > currentSchemaVersion) {
      problems.add('配置版本 $schemaVersion 高于当前 $currentSchemaVersion');
    }
    if (fsrsVersion != '6') {
      problems.add('不支持的 FSRS 版本 $fsrsVersion');
    }
    var retention =
        read<num>('desired_retention')?.toDouble() ?? defaults.desiredRetention;
    if (retention <= 0 || retention > 1) {
      problems.add('desired_retention 超出 (0,1]');
      retention = defaults.desiredRetention;
    }
    final newPerDay = read<int>('new_per_day') ?? defaults.newPerDay;
    final reviewPerDay = read<int>('review_per_day') ?? defaults.reviewPerDay;
    final sessionCap = read<int>('session_cap') ?? defaults.sessionCap;
    if (newPerDay < 0 || reviewPerDay <= 0 || sessionCap <= 0) {
      problems.add('每日限额必须为正');
    }
    final learning =
        readIntList('learning_steps_min') ?? defaults.learningStepsMin;
    final relearn =
        readIntList('relearn_steps_min') ?? defaults.relearnStepsMin;
    final autoBury =
        read<bool>('auto_bury_siblings') ?? defaults.autoBurySiblings;
    var leechThreshold =
        read<int>('leech_threshold') ?? defaults.leechThreshold;
    if (leechThreshold < 0 || leechThreshold > 100) {
      problems.add('leech_threshold 超出 0–100');
      leechThreshold = defaults.leechThreshold;
    }
    final leechAction = LeechAction.fromWire(read<String>('leech_action'));
    final fsrsParameters = readDoubleList('fsrs_parameters');
    final reviewInputMode = ReviewInputMode.tryFromWire(
      read<String>('review_input_mode'),
    );

    if (problems.isNotEmpty) {
      return (config: defaults, problems: problems);
    }
    return (
      config: DeckConfig(
        schemaVersion: schemaVersion,
        fsrsVersion: fsrsVersion,
        desiredRetention: retention,
        learningStepsMin: learning,
        relearnStepsMin: relearn,
        newPerDay: newPerDay,
        reviewPerDay: reviewPerDay,
        sessionCap: sessionCap,
        autoBurySiblings: autoBury,
        leechThreshold: leechThreshold,
        leechAction: leechAction,
        fsrsParameters: fsrsParameters,
        reviewInputMode: reviewInputMode,
      ),
      problems: const [],
    );
  }
}

/// Deck 即科目（§5.9）：name 就是科目名，不设 subjects 表。
class Deck {
  const Deck({
    required this.id,
    required this.name,
    required this.config,
    required this.createdAt,
    this.parentId,
    this.configProblems = const [],
  });

  final int id;
  final String name;
  final DeckConfig config;
  final DateTime createdAt;

  /// 父科目 id（v3.3，契约 §2.13 限 2 层）。null = 根科目。
  final int? parentId;

  final List<String> configProblems;

  /// copyWith 里 [clearParent] 是必需的：`parentId: null` 在 Dart 里与
  /// 「没传这个参数」无法区分，而「移回顶层」正是要把非空改成 null。
  Deck copyWith({
    String? name,
    DeckConfig? config,
    int? parentId,
    bool clearParent = false,
  }) => Deck(
    id: id,
    name: name ?? this.name,
    config: config ?? this.config,
    createdAt: createdAt,
    parentId: clearParent ? null : (parentId ?? this.parentId),
    configProblems: configProblems,
  );
}

abstract interface class DeckRepository {
  Future<List<Deck>> listDecks();

  /// [parentId] 非空即建子科目；父必须是根科目（契约 §2.13 限 2 层）。
  Future<Deck> createDeck(
    String name, {
    DeckConfig config = DeckConfig.defaults,
    int? parentId,
  });

  Future<void> renameDeck(int deckId, String name);

  Future<void> updateConfig(int deckId, DeckConfig config);

  /// 移动到 [newParentId]（null = 移回顶层）。
  ///
  /// 三层会被拒绝：父必须是根；自己有子科目时也不能被挂到别人下面，
  /// 否则子科目就成了第三层。返回 false 表示没动。
  Future<bool> moveDeck(int deckId, int? newParentId);

  /// 软删除。父科目会**连同全部子科目**一起进回收站（契约 §2.13）。
  /// 返回一并删掉的子科目数。
  Future<int> archiveDeck(int deckId);

  /// 各科（含子科目）今天到期的卡数。[scopeIds] 为 null 表示全部科目。
  Future<Map<int, int>> dueCountsByDeck({
    required DateTime now,
    List<int>? scopeIds,
  });

  /// 各科卡数（直接属于该科的，不含子科目）。科目页的画数与删除提示都用它。
  Future<Map<int, int>> cardCountsByDeck();
}
