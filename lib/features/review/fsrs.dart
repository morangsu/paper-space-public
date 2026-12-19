import 'dart:math' as math;

import 'package:fsrs/fsrs.dart' as fsrs;

import '../../core/format.dart';
import '../cards/models.dart';
import '../decks/models.dart';
import 'fsrs_parameters.dart';

/// 四档评分（§6.2.3）。
enum Grade {
  again(1, '重来'),
  hard(2, '困难'),
  good(3, '良好'),
  easy(4, '简单');

  const Grade(this.value, this.label);

  final int value;
  final String label;

  static Grade fromValue(int value) => switch (value) {
    1 => Grade.again,
    2 => Grade.hard,
    3 => Grade.good,
    4 => Grade.easy,
    _ => throw ArgumentError('非法评分：$value'),
  };

  fsrs.Rating get rating => switch (this) {
    Grade.again => fsrs.Rating.again,
    Grade.hard => fsrs.Rating.hard,
    Grade.good => fsrs.Rating.good,
    Grade.easy => fsrs.Rating.easy,
  };
}

/// 交给引擎的卡片快照（domain 类型，不暴露 fsrs 包）。
class FsrsCardSnapshot {
  const FsrsCardSnapshot({
    required this.state,
    required this.stepIdx,
    required this.stability,
    required this.difficulty,
    required this.due,
    required this.lastReview,
  });

  final CardState state;
  final int stepIdx;
  final double? stability;
  final double? difficulty;
  final DateTime due;
  final DateTime? lastReview;

  FsrsCardSnapshot copyWith({
    CardState? state,
    int? stepIdx,
    double? stability,
    double? difficulty,
    DateTime? due,
    DateTime? lastReview,
  }) => FsrsCardSnapshot(
    state: state ?? this.state,
    stepIdx: stepIdx ?? this.stepIdx,
    stability: stability ?? this.stability,
    difficulty: difficulty ?? this.difficulty,
    due: due ?? this.due,
    lastReview: lastReview ?? this.lastReview,
  );
}

class FsrsReviewResult {
  const FsrsReviewResult({
    required this.state,
    required this.stepIdx,
    required this.stability,
    required this.difficulty,
    required this.due,
    required this.at,
  });

  final CardState state;
  final int stepIdx;
  final double stability;
  final double difficulty;
  final DateTime due;
  final DateTime at;

  Duration get interval => due.difference(at);
}

/// §6.2.2 版本抽象：domain 只依赖此接口，V1 只有 FsrsV6Engine 一个实现。
abstract interface class FsrsEngine {
  String get version;

  /// fsrs-6 公式中的 DECAY = -parameters[20] = -0.2（绝对值 5 = 1/parameters[20]，
  /// 用于推导 FACTOR）；保留符号以便 I(S) 与 R(t,S) 直接复用。
  double get decay;

  ({double stability, double difficulty}) initial(Grade grade);

  FsrsReviewResult review(
    FsrsCardSnapshot current, {
    required Grade grade,
    required DateTime at,
  });

  double intervalFor(double stability);
}

/// 封装官方纯 Dart 包 fsrs 2.0.1（FSRS-6），并补两条实跑得出的硬约束：
/// ① enableFuzzing 固定 false；② 同日 Hard 不降低 stability（对齐 py-fsrs 6.3.4 / fsrs-rs 7.0.0）。
class FsrsV6Engine implements FsrsEngine {
  FsrsV6Engine(this.config)
    : _parameters = List<double>.unmodifiable(
        effectiveFsrsParameters(config.fsrsParameters),
      ),
      _scheduler = fsrs.Scheduler(
        parameters: effectiveFsrsParameters(config.fsrsParameters),
        desiredRetention: config.desiredRetention,
        learningSteps: [
          for (final m in config.learningStepsMin) Duration(minutes: m),
        ],
        relearningSteps: [
          for (final m in config.relearnStepsMin) Duration(minutes: m),
        ],
        maximumInterval: maximumInterval,
        enableFuzzing: false,
      );

  static const int maximumInterval = 36500;

  final DeckConfig config;
  final List<double> _parameters;
  final fsrs.Scheduler _scheduler;

  @override
  String get version => '6';

  @override
  double get decay => -_parameters[20];

  @override
  ({double stability, double difficulty}) initial(Grade grade) {
    final probe = fsrs.Card(
      cardId: 1,
      state: fsrs.State.learning,
      step: 0,
      due: DateTime.utc(2000),
    );
    final result = _scheduler.reviewCard(
      probe,
      grade.rating,
      reviewDateTime: DateTime.utc(2000),
    );
    return (
      stability: result.card.stability!,
      difficulty: result.card.difficulty!,
    );
  }

  /// 引擎的 I(S)（下一间隔天数）：round((S/FACTOR)·(r^(1/DECAY) − 1))，下限 1 天上限 36500 天。
  /// 库内对应方法是私有的，这里按其同一公式实现，并用官方四档向量单测锁定。
  @override
  double intervalFor(double stability) {
    final factor = math.pow(0.9, 1 / decay).toDouble() - 1;
    final raw =
        stability / factor * (math.pow(config.desiredRetention, 1 / decay) - 1);
    final days = raw.round();
    return days.clamp(1, maximumInterval).toDouble();
  }

  @override
  FsrsReviewResult review(
    FsrsCardSnapshot current, {
    required Grade grade,
    required DateTime at,
  }) {
    final prevStability = current.stability;
    final prevLastReview = current.lastReview;
    final card = _toFsrsCard(current);
    final result = _scheduler.reviewCard(
      card,
      grade.rating,
      reviewDateTime: at,
    );
    var out = result.card;

    final sameDay =
        prevLastReview != null && at.difference(prevLastReview).inDays < 1;
    if (grade == Grade.hard &&
        sameDay &&
        prevStability != null &&
        out.stability != null &&
        out.stability! < prevStability) {
      out = out.copyWith(stability: prevStability);
    }

    return FsrsReviewResult(
      state: _fromFsrsState(out.state),
      stepIdx: out.step ?? 0,
      stability: out.stability ?? 0,
      difficulty: out.difficulty ?? 0,
      due: out.due,
      at: at,
    );
  }

  fsrs.Card _toFsrsCard(FsrsCardSnapshot snapshot) {
    final (state, step) = switch (snapshot.state) {
      CardState.newCard => (fsrs.State.learning, 0),
      CardState.learning => (fsrs.State.learning, snapshot.stepIdx),
      CardState.review => (fsrs.State.review, null),
      CardState.relearning => (fsrs.State.relearning, snapshot.stepIdx),
    };
    final isNew = snapshot.stability == null || snapshot.stability! <= 0;
    return fsrs.Card(
      cardId: 1,
      state: state,
      step: step,
      stability: isNew ? null : snapshot.stability,
      difficulty: isNew ? null : snapshot.difficulty,
      due: snapshot.due,
      lastReview: isNew ? null : snapshot.lastReview,
    );
  }

  CardState _fromFsrsState(fsrs.State state) => switch (state) {
    fsrs.State.learning => CardState.learning,
    fsrs.State.review => CardState.review,
    fsrs.State.relearning => CardState.relearning,
  };
}

/// 四档预览：只算不改，供底部按钮显示「下一间隔」。
class GradePreview {
  const GradePreview({
    required this.grade,
    required this.interval,
    required this.label,
  });

  final Grade grade;
  final Duration interval;
  final String label;

  static String labelOf(Duration d) {
    if (d.inDays >= 1) return dayIntervalLabel(d.inDays.toDouble());
    return shortIntervalLabel(d);
  }
}

List<GradePreview> previewGrades(
  FsrsEngine engine,
  FsrsCardSnapshot snapshot,
  DateTime at,
) {
  return [
    for (final grade in Grade.values)
      () {
        final result = engine.review(snapshot, grade: grade, at: at);
        return GradePreview(
          grade: grade,
          interval: result.interval,
          label: GradePreview.labelOf(result.interval),
        );
      }(),
  ];
}
