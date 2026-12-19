import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/review_input_mode.dart';

void main() {
  group('DeckConfig 解析与校验（§5.7）', () {
    test('空配置回退默认值且不报错', () {
      final parsed = DeckConfig.parse(null);
      expect(parsed.problems, isEmpty);
      expect(parsed.config.newPerDay, 20);
      expect(parsed.config.reviewPerDay, 200);
      expect(parsed.config.sessionCap, 20);
      expect(parsed.config.desiredRetention, 0.9);
      expect(parsed.config.learningStepsMin, [1, 10]);
      expect(parsed.config.relearnStepsMin, [10]);
      expect(parsed.config.fsrsVersion, '6');
    });

    test('合法配置按原值解析', () {
      final raw = jsonEncode({
        'schema_version': 1,
        'fsrs_version': '6',
        'desired_retention': 0.85,
        'learning_steps_min': [2, 15],
        'relearn_steps_min': [20],
        'new_per_day': 30,
        'review_per_day': 300,
        'session_cap': 25,
      });
      final parsed = DeckConfig.parse(raw);
      expect(parsed.problems, isEmpty);
      expect(parsed.config.desiredRetention, 0.85);
      expect(parsed.config.learningStepsMin, [2, 15]);
      expect(parsed.config.newPerDay, 30);
      expect(parsed.config.reviewPerDay, 300);
      expect(parsed.config.sessionCap, 25);
    });

    test('retention 越界 → 回退默认并报告', () {
      final parsed = DeckConfig.parse(jsonEncode({'desired_retention': 1.5}));
      expect(parsed.problems, isNotEmpty);
      expect(parsed.config.desiredRetention, 0.9);
    });

    test('步骤含非法值 → 回退默认并报告', () {
      final parsed = DeckConfig.parse(
        jsonEncode({
          'learning_steps_min': [1, -3],
        }),
      );
      expect(parsed.problems, isNotEmpty);
      expect(parsed.config.learningStepsMin, [1, 10]);
    });

    test('不支持的 FSRS 版本 → 回退默认并报告', () {
      final parsed = DeckConfig.parse(jsonEncode({'fsrs_version': '7'}));
      expect(parsed.problems.any((p) => p.contains('FSRS')), isTrue);
      expect(parsed.config.fsrsVersion, '6');
    });

    test('坏 JSON → 回退默认并报告', () {
      final parsed = DeckConfig.parse('{not json');
      expect(parsed.problems, isNotEmpty);
      expect(parsed.config.newPerDay, 20);
    });

    test('toJson/parse 往返一致', () {
      const config = DeckConfig(
        desiredRetention: 0.87,
        newPerDay: 12,
        sessionCap: 15,
      );
      final parsed = DeckConfig.parse(jsonEncode(config.toJson()));
      expect(parsed.problems, isEmpty);
      expect(parsed.config.desiredRetention, 0.87);
      expect(parsed.config.newPerDay, 12);
      expect(parsed.config.sessionCap, 15);
    });

    test('review_input_mode 可选：缺省跟随全局，未知值忽略', () {
      expect(DeckConfig.defaults.reviewInputMode, isNull);
      final cfg = DeckConfig.defaults.copyWith(
        reviewInputMode: ReviewInputMode.dictation,
      );
      final json = cfg.toJson();
      expect(json['review_input_mode'], 'dictation');
      expect(
        DeckConfig.parse(jsonEncode(json)).config.reviewInputMode,
        ReviewInputMode.dictation,
      );
      final cleared = cfg.copyWith(clearReviewInputMode: true);
      expect(cleared.toJson().containsKey('review_input_mode'), isFalse);
      expect(
        DeckConfig.parse(jsonEncode(cleared.toJson())).config.reviewInputMode,
        isNull,
      );
      expect(
        DeckConfig.parse('{"review_input_mode":"not-a-mode"}')
            .config
            .reviewInputMode,
        isNull,
      );
    });
  });
}
