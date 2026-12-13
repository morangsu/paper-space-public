import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/ai/ai_card_parser.dart';

void main() {
  group('基本解析', () {
    test('单个 Q/A', () {
      final r = parseCardsFromText('Q: 什么是线粒体？\nA: 供能细胞器');
      expect(r.length, 1);
      expect(r.cards.first.front, '什么是线粒体？');
      expect(r.cards.first.back, '供能细胞器');
    });

    test('多个 Q/A 依次解析', () {
      final r = parseCardsFromText('Q: 一\nA: 甲\nQ: 二\nA: 乙\nQ: 三\nA: 丙');
      expect(r.length, 3);
      expect(r.cards.map((c) => c.front), ['一', '二', '三']);
      expect(r.cards.map((c) => c.back), ['甲', '乙', '丙']);
    });

    test('中文标记也能识别', () {
      final r = parseCardsFromText('问：什么是 FSRS？\n答：间隔重复算法');
      expect(r.length, 1);
      expect(r.cards.first.front, '什么是 FSRS？');
      expect(r.cards.first.back, '间隔重复算法');
    });
  });

  group('宽容度', () {
    test('允许编号与项目符号', () {
      final r = parseCardsFromText('1. Q: 一\n1. A: 甲\n2. Q: 二\n2. A: 乙');
      expect(r.length, 2);
      expect(r.cards.first.front, '一');
    });

    test('允许 Markdown 加粗标记', () {
      final r = parseCardsFromText('**Q:** 一\n**A:** 甲');
      expect(r.length, 1);
      expect(r.cards.first.front, '一');
      expect(r.cards.first.back, '甲');
    });

    test('多行答案会被合并', () {
      final r = parseCardsFromText('Q: 一\nA: 甲\n乙\n丙');
      expect(r.length, 1);
      expect(r.cards.first.back, '甲\n乙\n丙');
    });

    test('空行与无关前置文字不影响解析', () {
      final r = parseCardsFromText('这是为你生成的卡片：\n\nQ: 一\nA: 甲\n\n希望有帮助。');
      expect(r.length, 1);
      expect(r.cards.first.front, '一');
    });
  });

  group('宁少勿错', () {
    test('只有 Q 没有 A 时计入跳过，不产出卡片', () {
      final r = parseCardsFromText('Q: 只有问题');
      expect(r.length, 0);
      expect(r.skipped, 1);
    });

    test('只有 A 没有 Q 时忽略', () {
      final r = parseCardsFromText('A: 游离答案');
      expect(r.length, 0);
      expect(r.skipped, 0);
    });

    test('完全没有标记时返回空', () {
      final r = parseCardsFromText('这是一段普通文字，没有任何问答标记。');
      expect(r.length, 0);
    });

    test('空输入返回空', () {
      expect(parseCardsFromText('').length, 0);
      expect(parseCardsFromText('   \n  ').length, 0);
    });

    test('前后混合：有效卡保留，残缺卡计入跳过', () {
      final r = parseCardsFromText('Q: 一\nA: 甲\nQ: 只有问题');
      expect(r.length, 1);
      expect(r.skipped, 1);
    });
  });
}
