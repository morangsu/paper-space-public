import 'package:flutter_test/flutter_test.dart';

import 'package:paper_space/features/ocr/ocr_result.dart';

OcrBlock block(String text, double score, double top, double left) => OcrBlock(
  text: text,
  confidence: score,
  left: left,
  top: top,
  right: left + 100,
  bottom: top + 20,
);

void main() {
  group('低置信度判定', () {
    test('0.80 是分界线，等于时算可信', () {
      expect(block('a', 0.80, 0, 0).lowConfidence, isFalse);
      expect(block('a', 0.799, 0, 0).lowConfidence, isTrue);
      expect(block('a', 0.20, 0, 0).lowConfidence, isTrue);
    });
  });

  group('阅读顺序', () {
    test('同一行按左到右，行间按上到下', () {
      final raw = [
        block('第二行右', 0.9, 40, 300),
        block('第一行右', 0.9, 0, 300),
        block('第二行左', 0.9, 40, 10),
        block('第一行左', 0.9, 0, 10),
      ];
      expect(OcrResult.readingOrder(raw).map((b) => b.text).toList(), [
        '第一行左',
        '第一行右',
        '第二行左',
        '第二行右',
      ]);
    });

    test('纵向轻微错位的同一行仍归一行（高 20、错位 8）', () {
      final raw = [
        block('b', 0.9, 8, 100),
        block('a', 0.9, 0, 10),
      ];
      expect(OcrResult.readingOrder(raw).map((b) => b.text).toList(), ['a', 'b']);
    });

    test('空输入返回空表', () {
      expect(OcrResult.readingOrder(const []), isEmpty);
    });
  });

  group('结局判定（契约 §2.16 四态）', () {
    test('没有块 = 没有文字', () {
      expect(OcrResult.outcomeOf(const []), OcrOutcome.noText);
    });

    test('全部低置信度 = 部分成功', () {
      final blocks = [block('a', 0.5, 0, 0), block('b', 0.6, 30, 0)];
      expect(OcrResult.outcomeOf(blocks), OcrOutcome.partial);
    });

    test('至少一行可信 = 成功', () {
      final blocks = [block('a', 0.5, 0, 0), block('b', 0.95, 30, 0)];
      expect(OcrResult.outcomeOf(blocks), OcrOutcome.success);
    });

    test('failed 构造带错误信息且无块', () {
      const failed = OcrResult.failed('模型没解包');
      expect(failed.outcome, OcrOutcome.failed);
      expect(failed.error, '模型没解包');
      expect(failed.isEmpty, isTrue);
    });
  });

  test('就地编辑只改文字，不动坐标与置信度', () {
    final before = block('原文', 0.42, 10, 12);
    final after = before.copyWith(text: '改过');
    expect(after.text, '改过');
    expect(after.confidence, before.confidence);
    expect(after.top, before.top);
    expect(after.lowConfidence, isTrue);
  });
}
