import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/cloze.dart';
import 'package:paper_space/features/settings/seed_service.dart';

/// v1 遗留的数据缺陷：种子里有条「填助词」的题被写成 basic 卡，
/// front 里直接带了字面的 `{}`，真机上原样显示成「「0」に適切な助詞を…」。
///
/// 现在它是**真填空卡**：`{{c1::へ}}` 隐藏成横线，答案面揭示。
void main() {
  late AppDatabase db;
  late SeedService seed;

  setUp(() {
    db = AppDatabase.inMemory();
    seed = SeedService(db);
  });
  tearDown(() async => db.close());

  test('播种后没有卡片残留字面 {}', () async {
    expect(await seed.ensureSeeded(seededVersion: 0), isTrue);
    final rows = await db
        .customSelect(
          "SELECT model_type, fields_json FROM notes WHERE source = 'seed'",
        )
        .get();
    expect(rows, isNotEmpty);
    for (final row in rows) {
      expect(
        row.read<String>('fields_json'),
        isNot(contains('「{}」')),
        reason: '字面的 {} 会原样显示在卡面上',
      );
    }
  });

  test('填空卡解析出 c1，隐藏面不泄露答案', () async {
    expect(await seed.ensureSeeded(seededVersion: 0), isTrue);
    final row = await db
        .customSelect(
          "SELECT n.fields_json, c.ord FROM notes n JOIN cards c ON c.note_id = n.id "
          "WHERE n.source = 'seed' AND n.model_type = 'cloze'",
        )
        .getSingle();
    final fields = Map<String, dynamic>.from(
      jsonDecode(row.read<String>('fields_json')) as Map,
    );
    final text = (fields['text'] as String?) ?? '';
    final template = ClozeTemplate.parse(text);
    expect(template.ords, contains(1));

    final ord = row.read<int>('ord');
    final hidden = template.render(targetOrd: ord);
    final revealed = template.render(targetOrd: ord, revealAll: true);

    expect(hidden, isNot(contains('へ')), reason: '隐藏面不能泄露答案');
    expect(revealed, contains('へ'));
  });

  test('种子版本已递增到 2（否则老库不会重新播种）', () {
    expect(SeedService.currentVersion, 2);
  });

  test('已有科目时不重复播种', () async {
    expect(await seed.ensureSeeded(seededVersion: 0), isTrue);
    expect(await seed.ensureSeeded(seededVersion: 1), isFalse);
  });

  test('修复已播种库里的旧坏卡（ensureSeeded 不会重播）', () async {
    // 手工造一条 v1 风格的坏种子卡。
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'basic',
            fieldsJson:
                '{"front":"「{}」に適切な助詞を入れなさい：駅＿＿行きます。",'
                '"back":"へ（または「に」）"}',
            source: 'seed',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: 1,
            ord: 0,
            state: 0,
            due: 1000,
          ),
        );

    // ensureSeeded 因为库非空而跳过——正是问题所在。
    expect(await seed.ensureSeeded(seededVersion: 0), isFalse);

    final repaired = await seed.repairLegacySeeds();
    expect(repaired, 1);

    final row = await db
        .customSelect(
          "SELECT model_type, fields_json FROM notes WHERE id = ?",
          variables: [Variable.withInt(noteId)],
        )
        .getSingle();
    expect(row.read<String>('model_type'), 'cloze');
    expect(row.read<String>('fields_json'), isNot(contains('「{}」')));

    final card = await db
        .customSelect(
          "SELECT ord FROM cards WHERE note_id = ?",
          variables: [Variable.withInt(noteId)],
        )
        .getSingle();
    expect(card.read<int>('ord'), 1, reason: '填空卡的 ord 要对应 c1');
  });

  test('修复不碰用户自己写的卡（哪怕 front 里带 {}）', () async {
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '我的科目', createdAt: 1000));
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'basic',
            fieldsJson: '{"front":"我的 {} 花括号","back":"b"}',
            source: 'user',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );

    expect(await seed.repairLegacySeeds(), 0);

    final row = await db
        .customSelect(
          "SELECT model_type FROM notes WHERE id = ?",
          variables: [Variable.withInt(noteId)],
        )
        .getSingle();
    expect(row.read<String>('model_type'), 'basic', reason: '用户的卡不能动');
  });

  test('已转成 cloze 的种子卡也会跟着刷新文案', () async {
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
    // 模拟「上一版修复过、但文案是旧的」状态。
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'cloze',
            fieldsJson: '{"text":"旧的不通顺句子 {{c1::へ}}"}',
            source: 'seed',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: 1,
            ord: 1,
            state: 0,
            due: 1000,
          ),
        );

    expect(await seed.repairLegacySeeds(), 1);

    final row = await db
        .customSelect(
          "SELECT fields_json FROM notes WHERE id = ?",
          variables: [Variable.withInt(noteId)],
        )
        .getSingle();
    final fields = Map<String, dynamic>.from(
      jsonDecode(row.read<String>('fields_json')) as Map,
    );
    expect(fields['text'], isNot(contains('旧的不通顺句子')));
    expect(fields['text'], contains('c1::'));
  });

  test('修复幂等：跑两次第二次不做事', () async {
    await db
        .into(db.decks)
        .insert(DecksCompanion.insert(name: '日语 N2', createdAt: 1000));
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'basic',
            fieldsJson: '{"front":"「{}」x","back":"b"}',
            source: 'seed',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: 1,
            ord: 0,
            state: 0,
            due: 1000,
          ),
        );

    expect(await seed.repairLegacySeeds(), 1);
    expect(await seed.repairLegacySeeds(), 0);
  });
}
