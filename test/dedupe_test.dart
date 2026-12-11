import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/cards/dedupe.dart';

void main() {
  group('去重管线（§6.3 顺序固定）', () {
    test('HTML 标签与实体解码后同键', () {
      final a = dedupeKey(front: '<b>Hello</b> &amp; world', back: 'A &lt; B');
      final b = dedupeKey(front: 'Hello & world', back: 'A < B');
      expect(a, b);
    });

    test('Unicode NFC：组合字符与预组合字符同键', () {
      final composed = dedupeKey(front: 'café', back: 'x');
      final decomposed = dedupeKey(front: 'cafe\u0301', back: 'x');
      expect(composed, decomposed);
    });

    test('空白折叠与大小写折叠', () {
      final a = dedupeKey(front: '  Hello   World  ', back: 'Answer');
      final b = dedupeKey(front: 'hello world', back: 'answer');
      expect(a, b);
    });

    test('不同内容产生不同键', () {
      expect(dedupeKey(front: 'a', back: 'b'), isNot(dedupeKey(front: 'a', back: 'c')));
    });

    test('键为 64 位 hex（SHA-256）', () {
      expect(dedupeKey(front: 'x', back: 'y'), matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('媒体引用识别（导入跳过依据）', () {
      expect(containsMediaReference('<img src="a.png">'), isTrue);
      expect(containsMediaReference('普通文本'), isFalse);
      expect(containsMediaReference('前 [sound:abc.mp3] 后'), isTrue);
    });

    test('stripHtml 去掉脚本与样式', () {
      expect(stripHtml('<b>answer</b><script>alert(1)</script>'), 'answer');
    });
  });
}
