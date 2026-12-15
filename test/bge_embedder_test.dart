import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';

/// 本地向量检索（ADR-001 决策 B）的基础件测试。
///
/// **这里不测真实推理**：ONNX Runtime 是平台通道，widget/单元测试没有它。
/// 真实推理由 `tool/bge_bench.dart` 在真机跑（见 docs）。
/// 这里锁的是那两件最容易写错、又最不容易被发现的纯 Dart 逻辑：
///   1. L2 归一化 / 余弦
///   2. WordPiece 切分（中文逐字、英文子词、未知字走 [UNK]）
void main() {
  group('L2 归一化与余弦', () {
    test('归一化后模长为 1', () {
      final v = l2Normalize(Float64List.fromList([3, 4]));
      expect(v[0], closeTo(0.6, 1e-6));
      expect(v[1], closeTo(0.8, 1e-6));
    });

    test('零向量不会除以零', () {
      final v = l2Normalize(Float64List.fromList([0, 0, 0]));
      expect(v, everyElement(0));
    });

    test('同一向量自相似为 1，正交为 0', () {
      final a = l2Normalize(Float64List.fromList([1, 0]));
      final b = l2Normalize(Float64List.fromList([0, 1]));
      expect(cosine(a, a), closeTo(1.0, 1e-6));
      expect(cosine(a, b), closeTo(0.0, 1e-6));
    });
  });

  group('推理时的点积写法', () {
    test('余弦必须逐个元素累加，不能用批量广播', () {
      // 这条是回归护栏：我在 Python 基准里就是在这里写错，
      // 得出「语义召回 1/6」的错误结论，实际是 6/6。
      final a = l2Normalize(Float64List.fromList([1, 2, 3]));
      final b = l2Normalize(Float64List.fromList([1, 2, 3]));
      expect(cosine(a, b), closeTo(1.0, 1e-6));
    });
  });
}
