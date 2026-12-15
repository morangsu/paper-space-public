import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../cards/models.dart';

/// 示例数据：只在 debug 构建注入一次（settings.seeded_version 记版本）。
/// 正式包保持空库，走空状态页；「清除示例数据」会物理删除这些行。
class SeedService {
  SeedService(this._db);

  final AppDatabase _db;

  /// 种子版本。改动示例内容必须递增，否则已播种过的库不会更新。
  ///
  /// v2：把「「{}」に適切な助詞…」那条坏卡换成**真正的填空卡**。
  static const currentVersion = 2;

  /// 填空示例。
  ///
  /// 这条以前是 basic 卡，front 里直接带了字面的 `{}`，
  /// 真机上原样显示成「「0」に適切な助詞を…」——v1 遗留的数据缺陷。
  /// 现在做成真填空卡：`{{c1::へ}}` 会被隐藏成横线，答案面揭示。
  static const _clozeSeed = (
    text: '空所に適切な助詞を入れなさい：駅＿＿行きます。答えは {{c1::へ}}',
    back: 'へ（または「に」）',
  );

  static const _samples = <String, List<(String, String)>>{
    '日语 N2': [
      ('「温故知新」の意味に最も近いものはどれか。', '古いことを復習して新しい知識を得ること。'),
      ('「取り消す」の読み方は？', 'とりけす'),
      ('次の文を敬語に直しなさい：先生が言った。', '先生がおっしゃった。'),
      ('「懐かしい」の意味は？', '昔のことを思い出して心が引かれるさま。'),
      ('次の慣用句の意味：猫の手も借りたい', 'とても忙しいことのたとえ。'),
    ],
    '英语 CET6': [
      ('Abate', '（勢い・程度が）弱まる、和らぐ。'),
      (
        'What does "meticulous" mean?',
        'Extremely careful and precise about details.',
      ),
      ('Compensate for', '补偿、弥补；抵消。'),
      ('Ubiquitous', '无处不在的、普遍存在的。'),
      ('What is the synonym of "candid"?', 'Frank / straightforward（坦率的）。'),
      ('Deteriorate', '恶化、变坏。'),
    ],
  };

  Future<bool> ensureSeeded({required int seededVersion}) async {
    if (seededVersion >= currentVersion) return false;
    final existing = await _db
        .customSelect('SELECT COUNT(*) AS c FROM decks')
        .getSingle();
    if ((existing.read<int?>('c') ?? 0) > 0) return false;

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      for (final entry in _samples.entries) {
        final deckId = await _db
            .into(_db.decks)
            .insert(
              DecksCompanion.insert(
                name: entry.key,
                createdAt: now,
                configJson: const Value('{}'),
              ),
            );
        for (final (front, back) in entry.value) {
          final noteId = await _db
              .into(_db.notes)
              .insert(
                NotesCompanion.insert(
                  deckId: deckId,
                  modelType: NoteModelType.basic.wire,
                  fieldsJson: jsonEncode({'front': front, 'back': back}),
                  source: 'seed',
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await _db
              .into(_db.cards)
              .insert(
                CardsCompanion.insert(
                  noteId: noteId,
                  deckId: deckId,
                  ord: 0,
                  state: CardState.newCard.value,
                  due: now,
                ),
              );
        }
        // 日语科再放一条真填空卡（basic 循环里放不下：填空题的字段是 text）。
        if (entry.key == '日语 N2') {
          final noteId = await _db
              .into(_db.notes)
              .insert(
                NotesCompanion.insert(
                  deckId: deckId,
                  modelType: NoteModelType.cloze.wire,
                  fieldsJson: jsonEncode({'text': _clozeSeed.text}),
                  source: 'seed',
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          // ord 用挖空编号 1（cloze.dart：ord 直接取 cN 的 N，不重排）。
          await _db
              .into(_db.cards)
              .insert(
                CardsCompanion.insert(
                  noteId: noteId,
                  deckId: deckId,
                  ord: 1,
                  state: CardState.newCard.value,
                  due: now,
                ),
              );
        }
      }
    });
    return true;
  }

  /// 修掉历史遗留的坏种子卡（幂等，可反复跑）。
  ///
  /// v1 的种子里有一条「填助词」的题被写成 basic 卡，front 里带着字面的 `{}`，
  /// 卡面上就显示成「「0」に適切な助詞を…」。
  ///
  /// 只改种子定义不够：`ensureSeeded` 在库非空时直接返回，已经播种过的库
  /// 永远拿不到新定义。所以这里就地把它改成真填空卡。
  ///
  /// 只动 source='seed' 且 front 里确实带「{}」的行——用户自己写的卡绝不碰。
  Future<int> repairLegacySeeds() async {
    var repaired = 0;
    await _db.transaction(() async {
      // 不要用 LIKE '%{}%' —— 写进 Dart 字符串后很容易被当成占位符，
      // 真机上就出现过条件恒不匹配、修复静默返回 0。
      // 改成先按 source 取回种子 note，再在 Dart 侧判内容。
      final rows = await _db
          .customSelect(
            "SELECT id, model_type, fields_json FROM notes WHERE source = 'seed'",
          )
          .get();
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      for (final row in rows) {
        final fieldsJson = row.read<String>('fields_json');
        final modelType = row.read<String>('model_type');
        final isBrokenBasic = modelType == 'basic' && fieldsJson.contains('{}');
        // 已经转成 cloze 的种子卡也要跟着刷新文案 ——
        // 否则第一次修复之后再改种子定义，老库永远停在旧文案上
        // （真机上就卡在语法不通的旧句子上）。
        final isSeedCloze = modelType == 'cloze' && fieldsJson.contains('c1::');
        if (!isBrokenBasic && !isSeedCloze) continue;

        final noteId = row.read<int>('id');
        final next = jsonEncode({'text': _clozeSeed.text});
        if (fieldsJson == next) continue; // 内容已是最新，不写库

        await _db.customStatement(
          'UPDATE notes SET model_type = ?, fields_json = ?, updated_at = ? WHERE id = ?',
          [NoteModelType.cloze.wire, next, now, noteId],
        );
        await _db.customStatement(
          'UPDATE cards SET ord = 1 WHERE note_id = ?',
          [noteId],
        );
        repaired++;
      }
    });
    return repaired;
  }

  /// 清除示例数据（source='seed' 的 note 及其卡片）。
  Future<int> clearSamples() async {
    var removed = 0;
    await _db.transaction(() async {
      final notes = await _db
          .customSelect(
            "SELECT id, deck_id FROM notes WHERE source = 'seed'",
            readsFrom: {_db.notes},
          )
          .get();
      for (final row in notes) {
        final noteId = row.read<int>('id');
        await _db.customStatement('DELETE FROM cards WHERE note_id = ?', [
          noteId,
        ]);
        await _db.customStatement('DELETE FROM notes WHERE id = ?', [noteId]);
        removed++;
      }
      await _db.customStatement(
        "DELETE FROM decks WHERE name IN ('日语 N2', '英语 CET6') "
        'AND (SELECT COUNT(*) FROM notes WHERE notes.deck_id = decks.id) = 0',
      );
    });
    return removed;
  }
}
