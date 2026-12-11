import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../cards/models.dart';

/// 示例数据：只在 debug 构建注入一次（settings.seeded_version 记版本）。
/// 正式包保持空库，走空状态页；「清除示例数据」会物理删除这些行。
class SeedService {
  SeedService(this._db);

  final AppDatabase _db;

  static const currentVersion = 1;

  static const _samples = <String, List<(String, String)>>{
    '日语 N2': [
      ('「温故知新」の意味に最も近いものはどれか。', '古いことを復習して新しい知識を得ること。'),
      ('「{}」に適切な助詞を入れなさい：駅＿＿行きます。', 'へ（または「に」）'),
      ('「取り消す」の読み方は？', 'とりけす'),
      ('次の文を敬語に直しなさい：先生が言った。', '先生がおっしゃった。'),
      ('「懐かしい」の意味は？', '昔のことを思い出して心が引かれるさま。'),
      ('次の慣用句の意味：猫の手も借りたい', 'とても忙しいことのたとえ。'),
    ],
    '英语 CET6': [
      ('Abate', '（勢い・程度が）弱まる、和らぐ。'),
      ('What does "meticulous" mean?', 'Extremely careful and precise about details.'),
      ('Compensate for', '补偿、弥补；抵消。'),
      ('Ubiquitous', '无处不在的、普遍存在的。'),
      ('What is the synonym of "candid"?', 'Frank / straightforward（坦率的）。'),
      ('Deteriorate', '恶化、变坏。'),
    ],
  };

  Future<bool> ensureSeeded({required int seededVersion}) async {
    if (seededVersion >= currentVersion) return false;
    final existing = await _db.customSelect('SELECT COUNT(*) AS c FROM decks').getSingle();
    if ((existing.read<int?>('c') ?? 0) > 0) return false;

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      for (final entry in _samples.entries) {
        final deckId = await _db.into(_db.decks).insert(
          DecksCompanion.insert(
            name: entry.key,
            createdAt: now,
            configJson: const Value('{}'),
          ),
        );
        for (final (front, back) in entry.value) {
          final noteId = await _db.into(_db.notes).insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: NoteModelType.basic.wire,
              fieldsJson: jsonEncode({'front': front, 'back': back}),
              source: 'seed',
              createdAt: now,
              updatedAt: now,
            ),
          );
          await _db.into(_db.cards).insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: 0,
              state: CardState.newCard.value,
              due: now,
            ),
          );
        }
      }
    });
    return true;
  }

  /// 清除示例数据（source='seed' 的 note 及其卡片）。
  Future<int> clearSamples() async {
    var removed = 0;
    await _db.transaction(() async {
      final notes = await _db.customSelect(
        "SELECT id, deck_id FROM notes WHERE source = 'seed'",
        readsFrom: {_db.notes},
      ).get();
      for (final row in notes) {
        final noteId = row.read<int>('id');
        await _db.customStatement('DELETE FROM cards WHERE note_id = ?', [noteId]);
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
