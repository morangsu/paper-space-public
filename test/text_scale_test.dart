import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/app/app.dart';

void main() {
  test('系统字号与 App 字号相乘', () {
    expect(combineTextScale(1.0, 1.0), 1.0);
    expect(combineTextScale(1.3, 1.0), 1.3);
    expect(combineTextScale(1.0, 1.5), 1.5);
    expect(combineTextScale(1.3, 1.5), closeTo(1.95, 1e-9));
  });

  test('极端值被钳制，坏值回退为 1.0', () {
    expect(combineTextScale(0.5, 1.0), 0.85);
    expect(combineTextScale(3.0, 1.5), 2.0);
    expect(combineTextScale(double.nan, 1.0), 1.0);
    expect(combineTextScale(1.0, -2), 1.0);
  });
}
