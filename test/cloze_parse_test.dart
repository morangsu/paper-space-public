import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/cards/cloze.dart';

void main() {
  test('单空：正面隐藏目标空，背面展开', () {
    final template = ClozeTemplate.parse('记忆力是{{c1::核心}}。');
    expect(template.ords, [1]);
    expect(template.render(targetOrd: 1), '记忆力是[...]。');
    expect(template.render(targetOrd: 1, revealAll: true), '记忆力是核心。');
    expect(template.fullText, '记忆力是核心。');
  });

  test('提示在正面显示为 [提示]', () {
    final template = ClozeTemplate.parse('{{c1::核心::名词}}');
    expect(template.render(targetOrd: 1), '[名词]');
    expect(template.render(targetOrd: 1, revealAll: true), '核心');
  });

  test('多个空按编号升序派生，ord 保持 cN 原值', () {
    final template = ClozeTemplate.parse('{{c2::二}} 和 {{c1::一}}');
    expect(template.ords, [1, 2]);
    expect(template.render(targetOrd: 1), '二 和 [...]');
    expect(template.render(targetOrd: 2), '[...] 和 一');
  });

  test('同一编号出现多次会一起隐藏/一起揭示', () {
    final template = ClozeTemplate.parse('{{c1::甲}} 与 {{c1::乙}} 都是 c1');
    expect(template.ords, [1]);
    expect(template.render(targetOrd: 1), '[...] 与 [...] 都是 c1');
    expect(template.render(targetOrd: 1, revealAll: true), '甲 与 乙 都是 c1');
  });

  test('跳号不影响 ord 列表（1、3）', () {
    final template = ClozeTemplate.parse('{{c1::A}}{{c3::C}}');
    expect(template.ords, [1, 3]);
  });

  test('嵌套挖空明确拒绝', () {
    expect(
      () => ClozeTemplate.parse('{{c1::外层{{c2::内层}}}}'),
      throwsA(isA<ClozeParseException>()),
    );
  });

  test('未闭合、空答案、没有挖空、孤立标记都报错', () {
    expect(() => ClozeTemplate.parse('{{c1::没有闭合'), throwsA(isA<ClozeParseException>()));
    expect(() => ClozeTemplate.parse('{{c1::   }}'), throwsA(isA<ClozeParseException>()));
    expect(() => ClozeTemplate.parse('一段没有挖空的文字'), throwsA(isA<ClozeParseException>()));
    expect(() => ClozeTemplate.parse('{{不是挖空}}'), throwsA(isA<ClozeParseException>()));
  });

  test('正文里的花括号之外的文本原样保留（含换行）', () {
    final template = ClozeTemplate.parse('第一行{{c1::空}}\n第二行');
    expect(template.render(targetOrd: 1, revealAll: true), '第一行空\n第二行');
  });
}