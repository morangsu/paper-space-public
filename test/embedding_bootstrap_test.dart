import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/ai/embedding_bootstrap.dart';
import 'package:paper_space/features/ai/embedding_index.dart';

Float32List _fakeEmbed(String text) {
  final v = Float32List(512);
  v[0] = 1;
  return v;
}

/// 数据变化后，EmbeddingBootstrap 应自动把待补齐的卡补完。
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('dataRevision 自增后后台补齐待向量卡', (tester) async {
    final deckId = await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语', createdAt: 1));
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"线粒体","back":"供能"}',
            source: 'test',
            createdAt: 1,
            updatedAt: 1,
          ),
        );
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 0,
            due: 1,
          ),
        );
    final indexer = EmbeddingIndexer(db, embed: (t) async => _fakeEmbed(t));
    expect(await indexer.pendingCount(), 1);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          embeddingIndexerProvider.overrideWithValue(indexer),
        ],
        child: const MaterialApp(home: EmbeddingBootstrap(child: SizedBox())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    // 首帧后会自己跑一轮；等推理落库。
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await indexer.pendingCount(), 0, reason: '进主壳后新卡应自动补齐');

    // 再改脏一张，通过 dataRevision 通知，不重启 App 也应补齐。
    await db.customStatement('UPDATE cards SET embedding_model_version = NULL');
    expect(await indexer.pendingCount(), 1);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EmbeddingBootstrap)),
    );
    container.read(dataRevisionProvider.notifier).bump();
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await indexer.pendingCount(), 0, reason: '数据变化通知后应自动补齐');
  });
}
