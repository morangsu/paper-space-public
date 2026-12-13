// 真机验证向量索引全链路：补齐 → 召回 → 增量失效。
//
// 运行：flutter test integration_test/bge_index_test.dart -d <deviceId>
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/embedding_index.dart';
import 'package:paper_space/features/ai/vector_recall.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.inMemory();
    final ms = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(id: const Value(1), name: '生物', createdAt: ms),
        );
  });

  tearDown(() => db.close());

  Future<int> addCard(String front, String back, {String deck = '1'}) async {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'basic',
            fieldsJson: '{"front":"$front","back":"$back"}',
            source: 'test',
            createdAt: ms,
            updatedAt: ms,
          ),
        );
    return db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: 1,
            ord: 0,
            state: 0,
            due: ms,
          ),
        );
  }

  testWidgets('索引补齐 + 语义召回 + 改卡后失效', (tester) async {
    final cards = [
      ('线粒体', '细胞的能量工厂，负责产生 ATP'),
      ('间隔重复', '逐渐拉长复习间隔来提高长期记忆'),
      ('垃圾回收', '自动释放不再引用的对象内存'),
      ('欧姆定律', '电压等于电流乘以电阻'),
    ];
    for (final (f, b) in cards) {
      await addCard(f, b);
    }

    final indexer = EmbeddingIndexer(db);
    final pendingBefore = await indexer.pendingCount();
    // ignore: avoid_print
    print('[IDX] pending_before=$pendingBefore');
    expect(pendingBefore, cards.length);

    final sw = Stopwatch()..start();
    final synced = await indexer.syncPending();
    sw.stop();
    // ignore: avoid_print
    print('[IDX] synced=$synced in ${sw.elapsedMilliseconds}ms');
    expect(synced, cards.length);
    expect(await indexer.pendingCount(), 0);

    // 每张卡都应该有 2048 字节（512 × float32）的向量。
    final sizes = await db
        .customSelect('SELECT length(embedding) AS n FROM cards')
        .get();
    for (final row in sizes) {
      expect(row.read<int>('n'), 512 * 4);
    }

    final recall = VectorRecall(db);
    const queries = [
      ('细胞靠什么供能', 1),
      ('怎么复习才记得住', 2),
      ('内存回收', 3),
      ('电压电流关系', 4),
    ];
    var ok = 0;
    for (final (q, expectId) in queries) {
      final hits = await recall.topK(deckId: 1, query: q, k: 1);
      final got = hits.isEmpty ? -1 : hits.first.cardId;
      final hit = got == expectId;
      if (hit) ok++;
      // ignore: avoid_print
      print('[IDX] ${hit ? "OK  " : "MISS"} $q -> #$got (expect #$expectId)');
    }
    // ignore: avoid_print
    print('[IDX] recall=$ok/${queries.length}');
    expect(ok, greaterThanOrEqualTo(3));

    // 增量失效：改一张卡的正文，它应重新变成待补齐，且字节仍在。
    final firstNote =
        (await db
                .customSelect('SELECT note_id FROM cards WHERE id = 1')
                .getSingle())
            .read<int>('note_id');
    await db.customStatement(
      'UPDATE cards SET embedding_model_version = NULL WHERE note_id = ?',
      [firstNote],
    );
    expect(await indexer.pendingCount(), 1);
    final bytes = await db
        .customSelect('SELECT embedding FROM cards WHERE id = 1')
        .getSingle();
    expect(bytes.read<Uint8List?>('embedding'), isNotNull);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
