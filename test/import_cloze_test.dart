import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/cards/dedupe.dart';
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
    deckId = (await DriftDeckRepository(db).createDeck('填空导入')).id;
  });

  tearDown(() async => db.close());

  ImportPreview previewWith(List<ImportRow> rows) => ImportPreview(
    fileName: 'x.apkg',
    format: 'apkg',
    total: rows.length,
    accepted: rows,
    skipped: const [],
    warnings: const [],
  );

  test('填空行按 cN 派生多张卡并计入写入数', () async {
    final preview = previewWith([
      const ImportRow(index: 1, front: '', back: '', clozeText: '{{c1::甲}} 与 {{c2::乙}}'),
    ]);
    expect(preview.accepted.single.derivedCardCount, 2);

    final report = await service.commit(deckId: deckId, preview: preview);
    expect(report.inserted, 2);
    expect(report.failed, 0);

    final list = await cards.listCards(deckId: deckId);
    expect(list.length, 2);
    expect(list.map((c) => c.ord).toSet(), {1, 2});
    expect(list.every((c) => c.modelType.wire == 'cloze'), isTrue);
    expect(list.firstWhere((c) => c.ord == 1).front, '[...] 与 乙');
  });

  test('填空题也参与去重（按展开后的答案文本）', () async {
    const text = '记忆力是{{c1::核心}}';
    await cards.createClozeNote(deckId: deckId, text: text);
    final keys = await service.existingDedupeKeys(deckId);
    expect(keys, contains(clozeDedupeKey(text)));
  });

  test('同一文件内两条相同填空会被跳过（dedupeKeySource 一致）', () {
    const a = ImportRow(index: 1, front: '', back: '', clozeText: '{{c1::甲}} 是 {{c2::乙}}');
    const b = ImportRow(index: 2, front: '', back: '', clozeText: '{{c2::甲}} 是 {{c1::乙}}');
    expect(a.dedupeKeySource, b.dedupeKeySource);
  });
}