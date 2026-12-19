import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/import/import_service.dart';
import 'package:paper_space/features/import/markdown_parser.dart';
import 'package:paper_space/features/import/models.dart';

void main() {
  test('Markdown：frontmatter/标题/标签被忽略，支持列表内联 问题::答案', () {
    final parsed = parseMarkdownBytes(
      utf8.encode('''
---
tags: [学习]
---
# 我的笔记

- 水的化学式::H2O
Questions?::Answer
问题::答案

#flashcard
'''),
    );
    expect(parsed.format, 'markdown');
    expect(parsed.accepted.length, 3);
    expect(parsed.accepted[0].front, '水的化学式');
    expect(parsed.accepted[0].back, 'H2O');
    expect(parsed.accepted[1].front, 'Questions?');
    expect(parsed.accepted[2].front, '问题');
    expect(parsed.accepted[2].back, '答案');
    expect(parsed.warnings, isEmpty);
  });

  test('Markdown：Q/A 块支持多行答案与中英文标签', () {
    final parsed = parseMarkdownBytes(
      utf8.encode('''
Q: 日本的首都？
A: 东京
也是关东地区

**问题：** 1+1=？
**答案：** 2
'''),
    );
    expect(parsed.accepted.length, 2);
    expect(parsed.accepted[0].front, '日本的首都？');
    expect(parsed.accepted[0].back, '东京\n也是关东地区');
    expect(parsed.accepted[1].front, '1+1=？');
    expect(parsed.accepted[1].back, '2');
  });

  test('Markdown：含媒体与缺少答案的条目跳过并报告', () {
    final parsed = parseMarkdownBytes(
      utf8.encode('''
Q: 看图
A: <img src="x.png">

Q: 只有问题
'''),
    );
    expect(parsed.total, 2);
    expect(parsed.accepted, isEmpty);
    expect(parsed.skipped.length, 2);
    expect(parsed.skipped[0].reason, ImportSkipReason.media);
    expect(parsed.skipped[1].reason, ImportSkipReason.invalid);
  });

  test('Markdown：代码围栏内的 :: 不当作卡片', () {
    final parsed = parseMarkdownBytes(
      utf8.encode('''
```
a::b
```
q::a
'''),
    );
    expect(parsed.accepted.length, 1);
    expect(parsed.accepted.single.front, 'q');
    expect(parsed.accepted.single.back, 'a');
  });

  test('ImportService 支持 .md 并写入当前科目、参与去重', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final service = ImportService(db);
    final cards = DriftCardRepository(db);
    final deckId = (await DriftDeckRepository(db).createDeck('Markdown 科目')).id;
    final bytes = utf8.encode('Q: 1+1=？\nA: 2\n\n水的化学式::H2O\n');
    final preview = await service.parse(
      fileName: 'notes.md',
      bytes: bytes,
      deckId: deckId,
    );
    expect(preview.format, 'markdown');
    expect(preview.accepted.length, 2);
    final report = await service.commit(deckId: deckId, preview: preview);
    expect(report.inserted, 2);
    final all = await cards.listCards(deckId: deckId);
    expect(all.length, 2);
    final again = await service.parse(
      fileName: 'notes.markdown',
      bytes: bytes,
      deckId: deckId,
    );
    expect(again.accepted, isEmpty);
    expect(again.skipped.length, 2);
  });
}
