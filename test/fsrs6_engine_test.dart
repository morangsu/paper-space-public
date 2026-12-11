import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs.dart';

/// 官方权重 A/B 与 docs/spike/fixtures/fsrs6_vectors.json 一致。
const paramsA = <double>[
  0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001,
  1.8722, 0.1666, 0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014,
  1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
];

void main() {
  final t0 = DateTime.utc(2026, 12, 1);

  group('fixture 向量（dart-fsrs 2.0.1 自身）', () {
    test('fixture 文件可读且行数符合预期', () {
      final file = File('test/fixtures/fsrs6_vectors.json');
      expect(file.existsSync(), isTrue);
      final fixture = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect((fixture['rows'] as List).length, greaterThanOrEqualTo(20));
    });

    test('重放 fixture 场景并逐位比对 S/D/interval/state/step', () {
      final fixture =
          jsonDecode(File('test/fixtures/fsrs6_vectors.json').readAsStringSync())
              as Map<String, dynamic>;
      final rows = (fixture['rows'] as List).cast<Map<String, dynamic>>();

      final actual = <String, Map<String, Object?>>{};
      final counter = <String, int>{};

      String key(String base) {
        final n = (counter[base] ?? 0) + 1;
        counter[base] = n;
        return '$base#$n';
      }

      void emit(String name, fsrs.Card card, DateTime at) {
        actual[key(name)] = {
          'state': card.state.value,
          'step': card.step,
          'S': card.stability,
          'D': card.difficulty,
          'ivl_s': card.due.difference(at).inSeconds,
        };
      }

      fsrs.Card rec(String name, fsrs.Scheduler scheduler, fsrs.Card card, fsrs.Rating rating, DateTime at) {
        final next = scheduler.reviewCard(card, rating, reviewDateTime: at).card;
        emit(name, next, at);
        return next;
      }

      // S1：长序列
      var scheduler = fsrs.Scheduler(parameters: paramsA, enableFuzzing: false);
      final seq1 = <fsrs.Rating>[
        ...List.filled(6, fsrs.Rating.good),
        ...List.filled(2, fsrs.Rating.again),
        ...List.filled(5, fsrs.Rating.good),
      ];
      var card = fsrs.Card(cardId: 1, state: fsrs.State.learning, step: 0, due: t0);
      var at = t0;
      for (final rating in seq1) {
        card = rec('S1-upstream-seq', scheduler, card, rating, at);
        at = card.due;
      }

      // S2：记忆曲线
      scheduler = fsrs.Scheduler(parameters: paramsA, enableFuzzing: false);
      card = fsrs.Card(cardId: 2, state: fsrs.State.learning, step: 0, due: t0);
      at = t0;
      final ratings2 = [
        fsrs.Rating.again,
        fsrs.Rating.good,
        fsrs.Rating.good,
        fsrs.Rating.good,
        fsrs.Rating.good,
        fsrs.Rating.good,
      ];
      final days = [0, 0, 1, 3, 8, 21];
      for (var i = 0; i < ratings2.length; i++) {
        at = at.add(Duration(days: days[i]));
        card = rec('S2-memo', scheduler, card, ratings2[i], at);
      }

      // S3：无学习步骤
      scheduler = fsrs.Scheduler(parameters: paramsA, learningSteps: const [], enableFuzzing: false);
      card = fsrs.Card(cardId: 3, state: fsrs.State.learning, step: 0, due: t0);
      card = rec('S3-nosteps-good', scheduler, card, fsrs.Rating.good, t0);
      card = rec('S3-nosteps-hard', scheduler, card, fsrs.Rating.hard, t0.add(const Duration(minutes: 1)));

      // S4：单步配置下的 Hard
      scheduler = fsrs.Scheduler(
        parameters: paramsA,
        learningSteps: const [Duration(minutes: 1)],
        enableFuzzing: false,
      );
      card = fsrs.Card(cardId: 4, state: fsrs.State.learning, step: 0, due: t0);
      rec('S4-one-step-hard', scheduler, card, fsrs.Rating.hard, t0);

      // S5/S6：官方 FSRS-6 权重
      scheduler = fsrs.Scheduler(parameters: fsrs.defaultParameters, enableFuzzing: false);
      for (final rating in fsrs.Rating.values) {
        card = fsrs.Card(cardId: 5, state: fsrs.State.learning, step: 0, due: t0);
        rec('S5-new-${rating.name}', scheduler, card, rating, t0);
      }
      for (final rating in fsrs.Rating.values) {
        card = fsrs.Card(
          cardId: 6,
          state: fsrs.State.review,
          stability: 10,
          difficulty: 5,
          due: t0,
          lastReview: t0.subtract(const Duration(days: 10)),
        );
        rec('S6-review-${rating.name}', scheduler, card, rating, t0);
      }

      var checked = 0;
      for (final row in rows) {
        final key0 = row['scen'] as String;
        final got = actual[key0];
        expect(got, isNotNull, reason: '缺少场景 $key0');
        expect(got!['state'], row['state'], reason: key0);
        expect(got['step'], row['step'], reason: key0);
        expect(got['ivl_s'], row['ivl_s'], reason: key0);
        expect((got['S'] as double), closeTo((row['S'] as num).toDouble(), 1e-9), reason: key0);
        expect((got['D'] as double), closeTo((row['D'] as num).toDouble(), 1e-9), reason: key0);
        checked++;
      }
      expect(checked, rows.length);
    });
  });

  group('FsrsV6Engine 封装层', () {
    final engine = FsrsV6Engine(DeckConfig.defaults);

    test('decay = -w20 = -0.2，绝对值 1/|decay| = 5（来源：FSRS-6 权重）', () {
      expect(engine.decay, closeTo(-0.2, 1e-12));
      expect(1 / engine.decay.abs(), closeTo(5, 1e-12));
    });

    test('New 四档 initial 具体数值（§6.2.3 官方权重）', () {
      final again = engine.initial(Grade.again);
      final hard = engine.initial(Grade.hard);
      final good = engine.initial(Grade.good);
      final easy = engine.initial(Grade.easy);
      expect(again.stability, closeTo(0.2172, 1e-9));
      expect(again.difficulty, closeTo(7.0114, 1e-9));
      expect(hard.stability, closeTo(1.1771, 1e-9));
      expect(hard.difficulty, closeTo(6.2431, 1e-4));
      expect(good.stability, closeTo(3.2602, 1e-9));
      expect(good.difficulty, closeTo(4.8846, 1e-4));
      expect(easy.stability, closeTo(16.1507, 1e-9));
      expect(easy.difficulty, closeTo(2.4824, 1e-4));
    });

    test('Review 四档 S/D/间隔具体数值（输入 S=10 D=5 间隔 10 天）', () {
      final real = FsrsCardSnapshot(
        state: CardState.review,
        stepIdx: 0,
        stability: 10,
        difficulty: 5,
        due: t0,
        lastReview: t0.subtract(const Duration(days: 10)),
      );
      final again = engine.review(real, grade: Grade.again, at: t0);
      final hard = engine.review(real, grade: Grade.hard, at: t0);
      final good = engine.review(real, grade: Grade.good, at: t0);
      final easy = engine.review(real, grade: Grade.easy, at: t0);

      expect(again.stability, closeTo(2.1640, 1e-4));
      expect(again.difficulty, closeTo(7.2961, 1e-4));
      expect(again.state, CardState.relearning);
      expect(again.interval, const Duration(minutes: 10));

      expect(hard.stability, closeTo(15.0064, 1e-4));
      expect(hard.difficulty, closeTo(6.1394, 1e-4));
      expect(hard.interval.inDays, 15);

      expect(good.stability, closeTo(32.8496, 1e-4));
      expect(good.difficulty, closeTo(4.9826, 1e-4));
      expect(good.interval.inDays, 33);

      expect(easy.stability, closeTo(78.5580, 1e-4));
      expect(easy.difficulty, closeTo(3.8259, 1e-4));
      expect(easy.interval.inDays, 79);
    });

    test('同一天 Hard 不降低 stability（封装层补齐）', () {
      final snapshot = FsrsCardSnapshot(
        state: CardState.learning,
        stepIdx: 1,
        stability: 2.5,
        difficulty: 5,
        due: t0,
        lastReview: t0.subtract(const Duration(hours: 1)),
      );
      final result = engine.review(snapshot, grade: Grade.hard, at: t0);
      expect(result.stability, greaterThanOrEqualTo(2.5));
    });

    test('跨天 Hard 不做同日钳制，允许自然下降', () {
      final snapshot = FsrsCardSnapshot(
        state: CardState.review,
        stepIdx: 0,
        stability: 10,
        difficulty: 5,
        due: t0,
        lastReview: t0.subtract(const Duration(days: 10)),
      );
      final hard = engine.review(snapshot, grade: Grade.hard, at: t0);
      expect(hard.stability, closeTo(15.0064, 1e-4));
    });

    test('intervalFor：retention=0.9 时约等于 S，且下限 1 天、上限 36500 天', () {
      expect(engine.intervalFor(10), closeTo(10, 1e-9));
      expect(engine.intervalFor(0.01).toInt(), 1);
      expect(engine.intervalFor(1e9).toInt(), FsrsV6Engine.maximumInterval);
    });

    test('四档预览返回四个确定间隔标签', () {
      final snapshot = FsrsCardSnapshot(
        state: CardState.review,
        stepIdx: 0,
        stability: 10,
        difficulty: 5,
        due: t0,
        lastReview: t0.subtract(const Duration(days: 10)),
      );
      final previews = previewGrades(engine, snapshot, t0);
      expect(previews.length, 4);
      expect(previews[0].grade, Grade.again);
      expect(previews[0].label, contains('分钟'));
      expect(previews[3].label, isNotEmpty);
      expect(previews.map((p) => p.grade).toList(), Grade.values);
    });
  });
}
