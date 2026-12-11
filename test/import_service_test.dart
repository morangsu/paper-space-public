import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/import/import_service.dart';
import 'package:paper_space/features/import/models.dart';

void main() {
  late AppDatabase db;
  late ImportService service;
  late DriftCardRepository cards;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    service = ImportService(db);
    cards = DriftCardRepository(db);
    deckId = (await DriftDeckRepository(db).createDeck('导入科目')).id;
  });

  tearDown(() async {
    await db.close();
  });

  test('CSV 解析 + 去重 + 事务写入', () async {
    final bytes = utf8.encode(
      'front,back\n已有题,已有答\n新题,新答\n已有题,已有答\n新题2,新答2\n',
    );
    // 先放一张同内容的卡片，模拟「库里已存在」
    await cards.createBasicCard(deckId: deckId, front: '已有题', back: '已有答');

    final preview = await service.parse(fileName: 'demo.csv', bytes: bytes, deckId: deckId);
    expect(preview.total, 4);
    expect(preview.accepted.length, 2); // 新题、新题2
    expect(
      preview.skipped.where((s) => s.reason == ImportSkipReason.duplicate).length,
      2,
    );

    final report = await service.commit(deckId: deckId, preview: preview);
    expect(report.inserted, 2);
    expect(report.failed, 0);

    final all = await cards.listCards(deckId: deckId);
    expect(all.length, 3);
    final stats = await cards.stats(deckId: deckId, now: DateTime.now().toUtc());
    expect(stats.newCards, 3);
  });

  test('同文件内重复也会被跳过', () async {
    final bytes = utf8.encode('front,back\n同题,同答\n同题,同答\n');
    final preview = await service.parse(fileName: 'dup.csv', bytes: bytes, deckId: deckId);
    expect(preview.accepted.length, 1);
    expect(preview.skipped.single.reason, ImportSkipReason.duplicate);
  });

  test('不支持的后缀直接拒绝', () async {
    await expectLater(
      service.parse(fileName: 'a.txt', bytes: utf8.encode('x'), deckId: deckId),
      throwsA(anything),
    );
  });

  test('导入后可正常取卡复习（新卡进队列）', () async {
    final preview = await service.parse(
      fileName: 'demo.csv',
      bytes: utf8.encode('front,back\n题,答\n'),
      deckId: deckId,
    );
    await service.commit(deckId: deckId, preview: preview);
    final list = await cards.listCards(deckId: deckId);
    expect(list.single.front, '题');
    expect(list.single.state.name, 'newCard');
  });
}
