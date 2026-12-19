import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/decks/models.dart';

void main() {
  test('V1.1 默认值：自动 bury 开、leech 阈值 8、动作挂起、配置 schema 3', () {
    expect(DeckConfig.defaults.autoBurySiblings, isTrue);
    expect(DeckConfig.defaults.leechThreshold, 8);
    expect(DeckConfig.defaults.leechAction, LeechAction.suspend);
    expect(DeckConfig.currentSchemaVersion, 3);
  });

  test('旧配置（schema 1、无新键）回退默认值且不报错', () {
    final parsed = DeckConfig.parse('{"schema_version": 1}');
    expect(parsed.problems, isEmpty);
    expect(parsed.config.leechThreshold, 8);
    expect(parsed.config.autoBurySiblings, isTrue);
    expect(parsed.config.leechAction, LeechAction.suspend);
  });

  test('新键解析、非法阈值回落默认并带问题', () {
    final parsed = DeckConfig.parse(
      '{"auto_bury_siblings": false, "leech_threshold": 3, "leech_action": "mark"}',
    );
    expect(parsed.config.autoBurySiblings, isFalse);
    expect(parsed.config.leechThreshold, 3);
    expect(parsed.config.leechAction, LeechAction.markOnly);

    final bad = DeckConfig.parse('{"leech_threshold": 999}');
    expect(bad.problems, isNotEmpty);
    expect(bad.config.leechThreshold, 8);
  });

  test('序列化包含新键', () {
    const cfg = DeckConfig(
      autoBurySiblings: false,
      leechThreshold: 5,
      leechAction: LeechAction.markOnly,
    );
    final json = cfg.toJson();
    expect(json['leech_threshold'], 5);
    expect(json['leech_action'], 'mark');
    expect(json['auto_bury_siblings'], false);
  });
}
