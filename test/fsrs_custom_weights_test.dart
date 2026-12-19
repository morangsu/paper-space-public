import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs/fsrs.dart' as fsrs;
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/fsrs_parameters.dart';

List<double> _custom() {
  final values = List<double>.of(fsrs.defaultParameters);
  values[2] = 4.0;
  values[20] = 0.3;
  return values;
}

void main() {
  test('FSRS 权重解析：JSON、逗号/空格/中文逗号与导出往返', () {
    final custom = _custom();
    final fromJson = parseFsrsParameters(jsonEncode(custom));
    expect(fromJson.error, isNull);
    expect(fromJson.parameters, custom);

    final commaText = custom.map((e) => e.toString()).join('，\n');
    final fromComma = parseFsrsParameters(commaText);
    expect(fromComma.error, isNull);
    expect(fromComma.parameters, custom);

    final encoded = encodeFsrsParameters(custom);
    final roundTrip = parseFsrsParameters(encoded);
    expect(roundTrip.error, isNull);
    expect(roundTrip.parameters, custom);
  });

  test('FSRS 权重解析/校验：数量、格式、边界与 NaN 拒绝', () {
    final custom = _custom();
    expect(parseFsrsParameters('').error, isNotNull);
    expect(parseFsrsParameters('[1, 2').error, contains('方括号'));
    expect(
      parseFsrsParameters(custom.take(20).join(', ')).error,
      contains('21'),
    );
    expect(
      parseFsrsParameters(
        (custom.map((e) => e.toString()).toList()..[5] = 'oops').join(', '),
      ).error,
      contains('有效数字'),
    );
    final tooLarge = List<double>.of(custom)..[0] = 100.1;
    expect(validateFsrsParameters(tooLarge), contains('超出允许范围'));
    final tooSmall = List<double>.of(custom)..[20] = 0.05;
    expect(validateFsrsParameters(tooSmall), contains('超出允许范围'));
    final nan = List<double>.of(custom)..[3] = double.nan;
    expect(validateFsrsParameters(nan), contains('有限数字'));
    expect(validateFsrsParameters(custom), isNull);
    expect(validateFsrsParameters(null), isNull);
    expect(effectiveFsrsParameters(custom), custom);
    expect(effectiveFsrsParameters(null), fsrs.defaultParameters);
  });

  test('DeckConfig schema 3：fsrs_parameters 往返、copyWith 清除与旧 schema 兼容', () {
    expect(DeckConfig.currentSchemaVersion, 3);
    expect(DeckConfig.defaults.fsrsParameters, isNull);
    expect(
      DeckConfig.defaults.toJson().containsKey('fsrs_parameters'),
      isFalse,
    );

    final custom = _custom();
    final raw = jsonEncode({
      'schema_version': 2,
      'desired_retention': 0.85,
      'fsrs_parameters': custom,
    });
    final parsed = DeckConfig.parse(raw);
    expect(parsed.problems, isEmpty);
    expect(parsed.config.schemaVersion, 2);
    expect(parsed.config.desiredRetention, 0.85);
    expect(parsed.config.fsrsParameters, custom);

    final saved = parsed.config.copyWith(newPerDay: 30);
    expect(saved.schemaVersion, 3);
    expect(jsonEncode(saved.toJson()), contains('fsrs_parameters'));
    expect(
      DeckConfig.parse(jsonEncode(saved.toJson())).config.fsrsParameters,
      custom,
    );

    final cleared = saved.copyWith(clearFsrsParameters: true);
    expect(cleared.fsrsParameters, isNull);
    expect(cleared.toJson().containsKey('fsrs_parameters'), isFalse);
  });

  test('DeckConfig 校验非法自定义权重：回退默认并带问题', () {
    final custom = _custom();
    final badLength = DeckConfig.parse(
      jsonEncode({
        'desired_retention': 0.85,
        'fsrs_parameters': custom.take(20).toList(),
      }),
    );
    expect(badLength.problems, isNotEmpty);
    expect(
      badLength.problems.any((p) => p.contains('fsrs_parameters')),
      isTrue,
    );
    expect(badLength.config.fsrsParameters, isNull);
    expect(badLength.config.desiredRetention, 0.9);

    final tooLarge = List<double>.of(custom)..[0] = 100.1;
    final badRange = DeckConfig.parse(
      jsonEncode({'fsrs_parameters': tooLarge}),
    );
    expect(badRange.problems, isNotEmpty);
    expect(badRange.config.fsrsParameters, isNull);

    final badType = DeckConfig.parse(
      jsonEncode({'fsrs_parameters': 'not-a-list'}),
    );
    expect(badType.problems, isNotEmpty);
    expect(badType.config.fsrsParameters, isNull);
  });

  test('FsrsV6Engine 使用自定义权重（initial 与 decay 随权重变化）', () {
    final custom = _custom();
    final engine = FsrsV6Engine(DeckConfig(fsrsParameters: custom));
    expect(engine.decay, closeTo(-0.3, 1e-12));
    final initial = engine.initial(Grade.good);
    expect(initial.stability, closeTo(4.0, 1e-9));
    final defaultEngine = FsrsV6Engine(DeckConfig.defaults);
    expect(defaultEngine.decay, closeTo(-0.2, 1e-12));
    expect(
      initial.stability,
      isNot(closeTo(defaultEngine.initial(Grade.good).stability, 1e-6)),
    );
    expect(engine.intervalFor(7), greaterThan(0));
  });

  test('DriftDeckRepository 持久化自定义权重并可恢复默认', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = DriftDeckRepository(db);
    final custom = _custom();
    final created = await repo.createDeck(
      '自定义权重牌组',
      config: DeckConfig(fsrsParameters: custom, desiredRetention: 0.87),
    );
    var decks = await repo.listDecks();
    expect(decks.single.config.fsrsParameters, custom);
    expect(decks.single.config.desiredRetention, 0.87);
    expect(decks.single.config.schemaVersion, 3);

    await repo.updateConfig(
      created.id,
      created.config.copyWith(clearFsrsParameters: true),
    );
    decks = await repo.listDecks();
    expect(decks.single.config.fsrsParameters, isNull);
  });
}
