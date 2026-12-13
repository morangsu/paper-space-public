import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/embedding_index.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> seedCard({String front = '线粒体', String back = '供能细胞器'}) async {
    final ms = DateTime.now().millisecondsSinceEpoch;
    // cards/notes 都有 deck_id 外键，必须先有牌组，否则触发 FK 约束失败。
    await db
        .into(db.decks)
        .insertOnConflictUpdate(
          DecksCompanion.insert(
            id: const Value(1),
            name: '测试科目',
            createdAt: ms,
          ),
        );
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

  test('新卡的 embedding 为空，计入待补齐', () async {
    await seedCard();
    final indexer = EmbeddingIndexer(db);
    expect(await indexer.pendingCount(), 1);
  });

  test('标记为过期只清版本，不清向量字节', () async {
    final cardId = await seedCard();
    final indexer = EmbeddingIndexer(db);
    // 先手工写入一个"算好的"向量与版本。
    await db.customStatement(
      'UPDATE cards SET embedding = ?, embedding_model_version = ? WHERE id = ?',
      [List<int>.filled(2048, 7), EmbeddingIndexer.modelVersion, cardId],
    );
    expect(await indexer.pendingCount(), 0);

    await indexer.markDirty([cardId]);
    // 版本被清空 → 又变成待补齐，但字节还在。
    expect(await indexer.pendingCount(), 1);
    final row = await db
        .customSelect(
          'SELECT embedding FROM cards WHERE id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    expect(row.read<Uint8List?>('embedding'), isNotNull);
  });

  test('字节往返：Float32List 存进去读回来一致', () {
    final v = Float32List(512);
    for (var i = 0; i < v.length; i++) {
      v[i] = i / 512.0;
    }
    final bytes = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      bytes.setFloat32(i * 4, v[i], Endian.little);
    }
    final back = EmbeddingIndexer.fromBytes(bytes.buffer.asUint8List());
    expect(back, isNotNull);
    for (var i = 0; i < v.length; i++) {
      expect(back![i], closeTo(v[i], 1e-7));
    }
  });

  test('字节长度不符（旧模型残留）返回 null', () {
    expect(EmbeddingIndexer.fromBytes(null), isNull);
    expect(EmbeddingIndexer.fromBytes(Uint8List(10)), isNull);
  });

  test('卡文本只取正文与标签，不含状态字段', () {
    final text = cardTextForEmbedding(
      modelType: 'basic',
      fieldsJson: '{"front":"欧姆定律","back":"U=IR"}',
      tagsJson: '["物理","电学"]',
    );
    expect(text, contains('欧姆定律'));
    expect(text, contains('U=IR'));
    expect(text, contains('物理'));
  });

  test('填空卡取 text，选择题取题干与选项', () {
    expect(
      cardTextForEmbedding(
        modelType: 'cloze',
        fieldsJson: '{"text":"线粒体是{{c1::能量}}工厂"}',
        tagsJson: '[]',
      ),
      contains('线粒体'),
    );
    final choice = cardTextForEmbedding(
      modelType: 'choice',
      fieldsJson: '{"question":"谁是能量工厂","options":["线粒体","核糖体"]}',
      tagsJson: '[]',
    );
    expect(choice, contains('能量工厂'));
    expect(choice, contains('核糖体'));
  });

  test('坏 JSON 返回空串，不抛异常', () {
    expect(
      cardTextForEmbedding(
        modelType: 'basic',
        fieldsJson: 'not json',
        tagsJson: '[]',
      ),
      isEmpty,
    );
  });
}
