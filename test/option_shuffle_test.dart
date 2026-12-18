import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/option_order.dart';
import 'package:paper_space/core/option_shuffle_store.dart';

void main() {
  group('选项顺序 helpers', () {
    test('关闭时保持原始顺序', () {
      const options = ['甲', '乙', '丙', '丁'];
      expect(
        optionDisplayOrder(options: options, seed: '2:q1', enabled: false),
        [0, 1, 2, 3],
      );
    });

    test('开启时对普通选项产生稳定排列(种子 2:q1 固定为 [2,1,0,3])', () {
      const options = ['甲', '乙', '丙', '丁'];
      final first = optionDisplayOrder(
        options: options,
        seed: '2:q1',
        enabled: true,
      );
      final second = optionDisplayOrder(
        options: options,
        seed: '2:q1',
        enabled: true,
      );
      expect(first, [2, 1, 0, 3]);
      expect(second, first);
      expect(originalOptionAt(first, 0), 2);
      expect(first.toSet(), {0, 1, 2, 3});
    });

    test('语义依赖选项不随机', () {
      const cases = <List<String>>[
        ['以上都对', '甲', '乙'],
        ['甲', '乙', '以上都不对'],
        ['A 和 B 都对', '甲', '乙'],
        ['甲', '乙', 'A、B'],
        ['甲', '乙', 'All of the above'],
        ['甲', '乙', 'None of the above'],
        ['甲', '乙', '全都正确'],
      ];
      for (final options in cases) {
        expect(optionOrderIsSensitive(options), isTrue, reason: '$options');
        expect(
          optionDisplayOrder(options: options, seed: 'x', enabled: true),
          List<int>.generate(options.length, (i) => i, growable: false),
        );
      }
    });

    test('普通选项不被误判为语义依赖', () {
      expect(optionOrderIsSensitive(['甲', '乙', '丙', '丁']), isFalse);
      expect(optionOrderIsSensitive(['正确', '错误']), isFalse);
      expect(optionOrderIsSensitive(['A', 'B', 'C']), isFalse);
    });
  });

  group('OptionShuffleStore', () {
    test('默认开，保存后在重启(重新打开 store)仍为关', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final store = DriftOptionShuffleStore(db);
      expect(await store.load(), isTrue);
      await store.save(false);
      expect(await DriftOptionShuffleStore(db).load(), isFalse);
      await store.save(true);
      expect(await store.load(), isTrue);
    });

    test('MemoryOptionShuffleStore 默认开并可切换', () async {
      final store = MemoryOptionShuffleStore();
      expect(await store.load(), isTrue);
      await store.save(false);
      expect(await store.load(), isFalse);
    });
  });
}
