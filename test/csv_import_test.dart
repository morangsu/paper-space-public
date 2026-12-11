import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/import/csv_parser.dart';
import 'package:paper_space/features/import/models.dart';

void main() {
  group('CSV 解析（§6.3 约定）', () {
    test('标准 front/back 表头 + 逗号', () {
      final rows = parseCsvBytes(utf8.encode('front,back\n问题1,答案1\n问题2,答案2\n'));
      expect(rows.format, 'csv');
      expect(rows.total, 2);
      expect(rows.accepted.length, 2);
      expect(rows.accepted.first.front, '问题1');
      expect(rows.accepted.first.back, '答案1');
    });

    test('中文表头 正面/背面', () {
      final rows = parseCsvBytes(utf8.encode('正面,背面\nQ,A'));
      expect(rows.accepted.single.front, 'Q');
      expect(rows.accepted.single.back, 'A');
    });

    test('制表符分隔可识别', () {
      final rows = parseCsvBytes(utf8.encode('front\tback\nQ\tA'));
      expect(rows.accepted.single.back, 'A');
    });

    test('UTF-8 BOM 被剥离', () {
      final bytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('front,back\nQ,A')];
      final rows = parseCsvBytes(bytes);
      expect(rows.accepted.single.front, 'Q');
    });

    test('无表头时按前两列导入并给出警告', () {
      final rows = parseCsvBytes(utf8.encode('Q1,A1\nQ2,A2'));
      expect(rows.accepted.length, 2);
      expect(rows.warnings, isNotEmpty);
    });

    test('引用内含逗号（RFC 4180）', () {
      final rows = parseCsvBytes(utf8.encode('front,back\n"a, b",c'));
      expect(rows.accepted.single.front, 'a, b');
    });

    test('空行与空字段被跳过', () {
      final rows = parseCsvBytes(utf8.encode('front,back\n,答\n问,\n问2,答2'));
      expect(rows.accepted.single.front, '问2');
      expect(rows.skipped.length, 2);
      expect(rows.skipped.first.reason, ImportSkipReason.invalid);
    });

    test('含媒体的行被跳过并标记原因', () {
      final rows = parseCsvBytes(utf8.encode('front,back\n<img src="a.png">,答\n问,答'));
      expect(rows.accepted.length, 1);
      expect(rows.skipped.single.reason, ImportSkipReason.media);
    });
  });
}
