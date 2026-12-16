import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/cards/templates.dart';

/// v3.1.0：自定义模板卡的存储与去重。
///
/// 核心保证：卡片自带**模板快照**，模板后来被改或被删，卡仍渲染得出来。
void main() {
  late AppDatabase db;
  late DriftCardRepository repo;
  late TemplateStore store;
  late int deckId;

  setUp(() async {
    db = AppDatabase.inMemory();
    repo = DriftCardRepository(db);
    store = TemplateStore(db);
    deckId = await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
  });
  tearDown(() async => db.close());

  const wordTemplate = CardTemplate(
    id: 1,
    name: '单词卡',
    builtin: false,
    fields: [
      TemplateField(key: 'word', label: '单词'),
      TemplateField(key: 'meaning', label: '释义'),
      TemplateField(key: 'example', label: '例句'),
    ],
  );

  test('建卡后 fields_json 带模板快照', () async {
    final cardId = await repo.createTemplateCard(
      deckId: deckId,
      template: wordTemplate,
      fields: const {
        'word': 'abate',
        'meaning': '减弱',
        'example': 'The storm abated.',
      },
    );
    expect(cardId, greaterThan(0));

    final row = await db
        .customSelect(
          'SELECT n.fields_json, n.model_type FROM notes n JOIN cards c ON c.note_id = n.id WHERE c.id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    expect(row.read<String>('model_type'), 'custom');

    final fields = Map<String, dynamic>.from(
      jsonDecode(row.read<String>('fields_json')) as Map,
    );
    expect(fields['word'], 'abate');
    expect(fields['meaning'], '减弱');
    final snap = Map<String, dynamic>.from(fields['_template'] as Map);
    expect(snap['name'], '单词卡');
    expect((snap['fields'] as List), hasLength(3));
  });

  test('模板事后被改名，旧卡仍按快照渲染', () async {
    final created = await store.create(
      name: '单词卡',
      fields: const [TemplateField(key: 'word', label: '单词')],
    );
    final cardId = await repo.createTemplateCard(
      deckId: deckId,
      template: created,
      fields: const {'word': 'abate'},
    );

    await store.update(created.copyWith(name: '改过的名字'));
    await store.delete(created.id);

    final row = await db
        .customSelect(
          'SELECT fields_json FROM notes n JOIN cards c ON c.note_id = n.id WHERE c.id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    final fields = Map<String, dynamic>.from(
      jsonDecode(row.read<String>('fields_json')) as Map,
    );
    final snap = Map<String, dynamic>.from(fields['_template'] as Map);
    expect(snap['name'], '单词卡', reason: '快照必须保留建卡时的名字');
  });

  test('countCardsUsingTemplate 按快照名统计', () async {
    final t = await store.create(
      name: '单词卡',
      fields: const [TemplateField(key: 'word', label: '单词')],
    );
    expect(await repo.countCardsUsingTemplate('单词卡'), 0);

    await repo.createTemplateCard(
      deckId: deckId,
      template: t,
      fields: const {'word': 'a'},
    );
    await repo.createTemplateCard(
      deckId: deckId,
      template: t,
      fields: const {'word': 'b'},
    );

    expect(await repo.countCardsUsingTemplate('单词卡'), 2);
    expect(await repo.countCardsUsingTemplate('别的模板'), 0);
  });

  test('自定义模板卡也进去重集合', () async {
    final t = await store.create(
      name: '单词卡',
      fields: const [
        TemplateField(key: 'word', label: '单词'),
        TemplateField(key: 'meaning', label: '释义'),
      ],
    );
    await repo.createTemplateCard(
      deckId: deckId,
      template: t,
      fields: const {'word': 'abate', 'meaning': '减弱'},
    );

    final keys = await repo.existingDedupeKeys(deckId);
    expect(keys, hasLength(1), reason: '导入判重靠它，漏了就会重复入库');
  });

  test('更新模板卡会替换内容与快照', () async {
    final t = await store.create(
      name: '单词卡',
      fields: const [TemplateField(key: 'word', label: '单词')],
    );
    final cardId = await repo.createTemplateCard(
      deckId: deckId,
      template: t,
      fields: const {'word': 'old'},
    );

    await repo.updateTemplateCard(
      cardId: cardId,
      template: t.copyWith(
        fields: const [
          TemplateField(key: 'word', label: '单词'),
          TemplateField(key: 'note', label: '备注'),
        ],
      ),
      fields: const {'word': 'new', 'note': '加了个字段'},
    );

    final row = await db
        .customSelect(
          'SELECT fields_json FROM notes n JOIN cards c ON c.note_id = n.id WHERE c.id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    final fields = Map<String, dynamic>.from(
      jsonDecode(row.read<String>('fields_json')) as Map,
    );
    expect(fields['word'], 'new');
    expect(fields['note'], '加了个字段');
    final snap = Map<String, dynamic>.from(fields['_template'] as Map);
    expect((snap['fields'] as List), hasLength(2));
    // 改模板卡也必须让向量过期，否则旧向量继续被召回。
    final vec = await db
        .customSelect(
          'SELECT embedding_model_version FROM cards WHERE id = ?',
          variables: [Variable.withInt(cardId)],
        )
        .getSingle();
    expect(vec.read<String?>('embedding_model_version'), isNull);
  });
}
