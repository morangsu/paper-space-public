import 'package:drift/drift.dart';
import 'package:fsrs_dart/fsrs_dart.dart' as rs;

import '../../core/db/database.dart';
import '../decks/models.dart';
import 'fsrs_parameters.dart';

/// 训练门槛：训练集 item 数至少达到该值才调用优化器（spike 观察：80–150
/// 个 item 会抛 NotEnoughData，300 个起可训练；留 300 作为保守起点）。
const int fsrsOptimizerMinimumItems = 300;

/// 应用门槛：训练后 log loss 需比当前参数至少降低该值，否则只展示不建议应用。
const double fsrsOptimizerMinimumLogLossImprovement = 0.001;

enum FsrsOptimizerStatus { insufficient, noImprovement, improved }

class FsrsIntervalPreviewRow {
  const FsrsIntervalPreviewRow({
    required this.label,
    required this.current,
    this.trained,
  });

  final String label;
  final Duration current;
  final Duration? trained;
}

/// 一次优化器分析的完整结果（只读；不写牌组配置）。
class FsrsOptimizerAnalysis {
  const FsrsOptimizerAnalysis({
    required this.logCount,
    required this.cardCount,
    required this.itemCount,
    required this.currentIsCustom,
    required this.currentParameters,
    required this.status,
    required this.message,
    required this.preview,
    this.currentLogLoss,
    this.currentRmseBins,
    this.trainedParameters,
    this.trainedLogLoss,
    this.trainedRmseBins,
    this.improvement,
    this.trainMs,
  });

  final int logCount;
  final int cardCount;
  final int itemCount;
  final bool currentIsCustom;
  final List<double> currentParameters;
  final FsrsOptimizerStatus status;
  final String message;
  final List<FsrsIntervalPreviewRow> preview;
  final double? currentLogLoss;
  final double? currentRmseBins;
  final List<double>? trainedParameters;
  final double? trainedLogLoss;
  final double? trainedRmseBins;
  final double? improvement;
  final int? trainMs;

  bool get canApply =>
      status == FsrsOptimizerStatus.improved &&
      trainedParameters != null &&
      trainedParameters!.length == fsrs6ParameterCount &&
      validateFsrsParameters(trainedParameters) == null;
}

/// 优化器网关：页面只依赖此接口，测试可替换为假实现。
abstract interface class FsrsOptimizerGateway {
  Future<FsrsOptimizerAnalysis> analyze({
    required int deckId,
    required List<int> scopeIds,
    required DeckConfig config,
    DateTime? now,
  });
}

/// 从主库读取牌组（含子科目范围）的复习日志，转换成 fsrs-rs 训练样本并运行优化器。
///
/// 本服务只读 review_logs/cards 并返回分析结果；写入牌组配置由优化器页面
/// 在用户确认后通过 DeckRepository 完成。训练在 fsrs_dart 内部 isolate 执行。
class FsrsOptimizerService implements FsrsOptimizerGateway {
  FsrsOptimizerService(this._db);

  final AppDatabase _db;

  static const int maxIntervalDays = 36500;

  @override
  Future<FsrsOptimizerAnalysis> analyze({
    required int deckId,
    required List<int> scopeIds,
    required DeckConfig config,
    DateTime? now,
  }) async {
    final current = effectiveFsrsParameters(config.fsrsParameters);
    final previewNow = (now ?? DateTime.now()).toUtc();
    final rows = await _loadRows(scopeIds);
    final logs = _mapLogs(rows);
    final cardCount = {for (final row in rows) row.cardId}.length;
    final items = rs.FsrsOptimizer.itemsFromLogs(logs);
    final currentPreview = _previewFor(config, current, previewNow);

    List<FsrsIntervalPreviewRow> buildPreview(Map<String, Duration>? trained) =>
        [
          for (final entry in currentPreview.entries)
            FsrsIntervalPreviewRow(
              label: entry.key,
              current: entry.value,
              trained: trained?[entry.key],
            ),
        ];

    FsrsOptimizerAnalysis make({
      required FsrsOptimizerStatus status,
      required String message,
      Map<String, Duration>? trainedPreview,
      double? currentLogLoss,
      double? currentRmseBins,
      List<double>? trainedParameters,
      double? trainedLogLoss,
      double? trainedRmseBins,
      double? improvement,
      int? trainMs,
    }) => FsrsOptimizerAnalysis(
      logCount: rows.length,
      cardCount: cardCount,
      itemCount: items.length,
      currentIsCustom: config.fsrsParameters != null,
      currentParameters: current,
      status: status,
      message: message,
      preview: buildPreview(trainedPreview),
      currentLogLoss: currentLogLoss,
      currentRmseBins: currentRmseBins,
      trainedParameters: trainedParameters,
      trainedLogLoss: trainedLogLoss,
      trainedRmseBins: trainedRmseBins,
      improvement: improvement,
      trainMs: trainMs,
    );

    if (items.length < fsrsOptimizerMinimumItems) {
      return make(
        status: FsrsOptimizerStatus.insufficient,
        message:
            '可用训练样本不足：需要至少 $fsrsOptimizerMinimumItems 个，当前有 ${items.length} 个'
            '（日志 ${rows.length} 条 / 卡片 $cardCount 张）。继续积累复习记录后再试。',
      );
    }

    final currentModel = rs.FsrsModel(parameters: current);
    final currentEval = await currentModel.evaluate(items);

    final sw = Stopwatch()..start();
    rs.FsrsModel trained;
    try {
      trained = await rs.FsrsOptimizer.computeParameters(
        items,
        version: rs.FsrsVersion.v6,
        numRelearningSteps: config.relearnStepsMin.length,
      );
    } on rs.FsrsNotEnoughDataException catch (e) {
      sw.stop();
      return make(
        status: FsrsOptimizerStatus.insufficient,
        message: '优化器认为可用数据仍不足：${e.message}。继续积累复习记录后再试。',
        currentLogLoss: currentEval.logLoss,
        currentRmseBins: currentEval.rmseBins,
        trainMs: sw.elapsedMilliseconds,
      );
    }
    sw.stop();
    final trainedEval = await trained.evaluate(items);
    final improvement = currentEval.logLoss - trainedEval.logLoss;
    final trainedParams = List<double>.unmodifiable(trained.parameters);
    final parameterError = validateFsrsParameters(trainedParams);
    final improved =
        parameterError == null &&
        improvement >= fsrsOptimizerMinimumLogLossImprovement;
    final trainedPreview = parameterError == null
        ? _previewFor(config, trainedParams, previewNow)
        : null;
    final String message;
    if (parameterError != null) {
      message = '训练出的参数不符合当前调度器约束（$parameterError），不能应用。';
    } else if (improved) {
      message =
          '训练后 log loss 改善 ${(improvement * 100).toStringAsFixed(2)} 个百分点，'
          '达到应用门槛；请确认预览后再应用。';
    } else {
      message =
          '训练后 log loss 未达到改善门槛（需降低至少 $fsrsOptimizerMinimumLogLossImprovement）；'
          '不建议应用。';
    }
    return make(
      status: improved
          ? FsrsOptimizerStatus.improved
          : FsrsOptimizerStatus.noImprovement,
      message: message,
      trainedPreview: trainedPreview,
      currentLogLoss: currentEval.logLoss,
      currentRmseBins: currentEval.rmseBins,
      trainedParameters: trainedParams,
      trainedLogLoss: trainedEval.logLoss,
      trainedRmseBins: trainedEval.rmseBins,
      improvement: improvement,
      trainMs: sw.elapsedMilliseconds,
    );
  }

  Future<List<_ReviewLogRow>> _loadRows(List<int> scopeIds) async {
    if (scopeIds.isEmpty) return const [];
    final placeholders = List.filled(scopeIds.length, '?').join(', ');
    final rows = await _db
        .customSelect(
          '''
      SELECT l.card_id AS card_id, l.grade AS grade,
             l.reviewed_at AS reviewed_at, l.state_before AS state_before,
             l.stability_after AS stability_after, l.difficulty_after AS difficulty_after
        FROM review_logs l
        JOIN cards c ON c.id = l.card_id
       WHERE l.card_id IS NOT NULL
         AND c.deleted_at IS NULL
         AND c.deck_id IN ($placeholders)
       ORDER BY l.card_id, l.reviewed_at, l.id
      ''',
          variables: [for (final id in scopeIds) Variable.withInt(id)],
          readsFrom: {_db.cards, _db.reviewLogs},
        )
        .get();
    return [
      for (final row in rows)
        _ReviewLogRow(
          cardId: row.read<int>('card_id'),
          grade: row.read<int>('grade'),
          reviewedAtMs: row.read<int>('reviewed_at'),
          stateBefore: row.read<int>('state_before'),
          stabilityAfter: row.read<double>('stability_after'),
          difficultyAfter: row.read<double>('difficulty_after'),
        ),
    ];
  }

  List<rs.FsrsReviewLog> _mapLogs(List<_ReviewLogRow> rows) {
    final out = <rs.FsrsReviewLog>[];
    int? lastCardId;
    DateTime? lastReviewedAt;
    double? lastStability;
    double? lastDifficulty;
    for (final row in rows) {
      if (row.cardId != lastCardId) {
        lastCardId = row.cardId;
        lastReviewedAt = null;
        lastStability = null;
        lastDifficulty = null;
      }
      final reviewedAt = DateTime.fromMillisecondsSinceEpoch(
        row.reviewedAtMs,
        isUtc: true,
      );
      final elapsed = lastReviewedAt == null
          ? Duration.zero
          : reviewedAt.difference(lastReviewedAt);
      final safeElapsed = elapsed.isNegative ? Duration.zero : elapsed;
      final phase = switch (row.stateBefore) {
        0 => null,
        1 => rs.FsrsPhase.learning,
        2 => rs.FsrsPhase.review,
        3 => rs.FsrsPhase.relearning,
        _ => null,
      };
      out.add(
        rs.FsrsReviewLog(
          cardId: row.cardId,
          rating: rs.FsrsRating.fromValue(row.grade),
          reviewedAt: reviewedAt,
          interval: Duration.zero,
          dueBefore: reviewedAt,
          elapsed: lastReviewedAt == null ? Duration.zero : safeElapsed,
          phaseBefore: phase,
          stepBefore: 0,
          memoryBefore: phase == null
              ? null
              : rs.FsrsMemoryState(
                  stability: (lastStability != null && lastStability > 0)
                      ? lastStability
                      : 1,
                  difficulty: (lastDifficulty != null && lastDifficulty > 0)
                      ? lastDifficulty
                      : 5,
                ),
          lastReviewBefore: phase == null
              ? null
              : (lastReviewedAt ?? reviewedAt.subtract(safeElapsed)),
          repsBefore: 0,
          lapsesBefore: 0,
        ),
      );
      lastReviewedAt = reviewedAt;
      lastStability = row.stabilityAfter;
      lastDifficulty = row.difficultyAfter;
    }
    return out;
  }

  Map<String, Duration> _previewFor(
    DeckConfig config,
    List<double> parameters,
    DateTime now,
  ) {
    final scheduler = rs.FsrsScheduler(
      model: rs.FsrsModel(parameters: parameters),
      desiredRetention: config.desiredRetention,
      learningSteps: [
        for (final m in config.learningStepsMin) Duration(minutes: m),
      ],
      relearningSteps: [
        for (final m in config.relearnStepsMin) Duration(minutes: m),
      ],
      maximumInterval: const Duration(days: maxIntervalDays),
      enableFuzz: false,
    );
    final card = rs.FsrsActiveCard(
      phase: rs.FsrsPhase.review,
      memory: rs.FsrsMemoryState(stability: 7, difficulty: 5),
      due: now,
      lastReview: now.subtract(const Duration(days: 7)),
      step: 0,
    );
    final preview = scheduler.preview(card, now: now);
    Duration intervalOf(rs.FsrsRating rating) {
      final diff = preview[rating].card.due.difference(now);
      return diff.isNegative ? Duration.zero : diff;
    }

    return {
      '重来': intervalOf(rs.FsrsRating.again),
      '困难': intervalOf(rs.FsrsRating.hard),
      '良好': intervalOf(rs.FsrsRating.good),
      '简单': intervalOf(rs.FsrsRating.easy),
    };
  }
}

class _ReviewLogRow {
  const _ReviewLogRow({
    required this.cardId,
    required this.grade,
    required this.reviewedAtMs,
    required this.stateBefore,
    required this.stabilityAfter,
    required this.difficultyAfter,
  });

  final int cardId;
  final int grade;
  final int reviewedAtMs;
  final int stateBefore;
  final double stabilityAfter;
  final double difficultyAfter;
}
