import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/sync/sync_passphrase.dart';

class _SequenceRandom implements Random {
  _SequenceRandom(this.values);

  final List<int> values;
  var _index = 0;

  @override
  int nextInt(int max) {
    final value = values[_index++];
    if (value >= max) throw StateError('value $value >= $max');
    return value;
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

void main() {
  test('生成 128 位随机口令：32 位小写十六进制', () {
    final a = generateSyncPassphrase();
    final b = generateSyncPassphrase();
    expect(a, hasLength(32));
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(a), isTrue);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(b), isTrue);
    expect(a, isNot(b));
  });

  test('按 CSPRNG 字节编码为十六进制', () {
    final random = _SequenceRandom(List<int>.generate(16, (i) => i * 16));
    expect(
      generateSyncPassphrase(random: random),
      '00102030405060708090a0b0c0d0e0f0',
    );
  });
}
