import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../decks/deck_tree.dart';
import 'cloze.dart';
import 'dedupe.dart';
import 'models.dart';
import 'templates.dart';

class DriftCardRepository implements CardRepository {
  DriftCardRepository(this._db);

  final AppDatabase _db;

  /// 取卡范围：v3.3 起父科目含子科目。占位串由 deck_tree 统一生成，
  /// 空表是 `(NULL)`（恒假），不会变成全库查询。
  @override
  Future<List<CardItem>> listCards({
    required int deckId,
    List<int>? deckIds,
    String query = '',
    List<String> tags = const [],
  }) async {
    final scope = (deckIds == null || deckIds.isEmpty) ? [deckId] : deckIds;
    final like = '%${query.trim()}%';
    final variables = <Variable<Object>>[
      for (final id in scope) Variable.withInt(id),
      Variable.withString(like),
      Variable.withString(like),
    ];
    var tagFilter = '';
    if (tags.isNotEmpty) {
      final placeholders = List.filled(tags.length, '?').join(', ');
      variables
        ..addAll(tags.map(Variable.withString))
        ..add(Variable.withInt(tags.length));
      // 与语义：命中数等于选中的标签数
      tagFilter =
          'AND (SELECT COUNT(DISTINCT je.value) FROM json_each(n.tags_json) je '
          'WHERE je.value IN ($placeholders)) = ?';
    }
    final rows = await _db
        .customSelect(
          '''
      SELECT c.*, n.model_type AS model_type, n.fields_json AS fields_json,
             n.tags_json AS tags_json
        FROM cards c
        JOIN notes n ON n.id = c.note_id
       WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL
         AND c.deck_id IN ${deckScopePlaceholders(scope)}
         AND (? = '%%' OR n.fields_json LIKE ?)
         $tagFilter
       ORDER BY c.due ASC
      ''',
          variables: variables,
          readsFrom: {_db.cards, _db.notes},
        )
        .get();
    return rows.map(_mapCard).toList();
  }

  @override
  Future<List<String>> availableTags(int deckId, {List<int>? deckIds}) async {
    final scope = (deckIds == null || deckIds.isEmpty) ? [deckId] : deckIds;
    final rows = await _db
        .customSelect(
          '''
      SELECT DISTINCT je.value AS tag
        FROM notes n, json_each(n.tags_json) je
       WHERE n.deck_id IN ${deckScopePlaceholders(scope)}
         AND n.deleted_at IS NULL
       ORDER BY tag ASC
      ''',
          variables: [for (final id in scope) Variable.withInt(id)],
          readsFrom: {_db.notes},
        )
        .get();
    return [for (final row in rows) row.read<String>('tag')];
  }

  @override
  Future<CardItem?> findCard(int cardId) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT c.*, n.model_type AS model_type, n.fields_json AS fields_json,
             n.tags_json AS tags_json
        FROM cards c
        JOIN notes n ON n.id = c.note_id
       WHERE c.id = ? AND c.deleted_at IS NULL AND n.deleted_at IS NULL
      ''',
          variables: [Variable.withInt(cardId)],
          readsFrom: {_db.cards, _db.notes},
        )
        .get();
    if (rows.isEmpty) return null;
    return _mapCard(rows.first);
  }

  @override
  Future<int> createBasicCard({
    required int deckId,
    required String front,
    required String back,
    List<String> tags = const [],
    String source = 'manual',
  }) async {
    final now = DateTime.now().toUtc();
    final ms = now.millisecondsSinceEpoch;
    return _db.transaction(() async {
      final noteId = await _db
          .into(_db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: NoteModelType.basic.wire,
              fieldsJson: jsonEncode({'front': front, 'back': back}),
              tagsJson: Value(jsonEncode(tags)),
              source: source,
              createdAt: ms,
              updatedAt: ms,
            ),
          );
      return _db
          .into(_db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: 0,
              state: CardState.newCard.value,
              due: ms,
              fsrsVersion: const Value(null),
            ),
          );
    });
  }

  @override
  Future<void> updateBasicCard({
    required int cardId,
    required String front,
    required String back,
    List<String> tags = const [],
  }) async {
    final card = await findCard(cardId);
    if (card == null) return;
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(
        _db.notes,
      )..where((t) => t.id.equals(card.noteId))).write(
        NotesCompanion(
          fieldsJson: Value(jsonEncode({'front': front, 'back': back})),
          tagsJson: Value(jsonEncode(tags)),
          updatedAt: Value(ms),
        ),
      );
      // 正文变了，向量就过期：置 NULL 让补齐任务重新算（ADR-001 B 的增量更新）。
      await _markEmbeddingDirty(card.noteId);
    });
  }

  /// 把某条笔记下所有卡的向量标记为过期。
  ///
  /// 只置空 embedding_model_version、**保留** embedding 字节：
  /// 万一下一轮补齐失败，旧向量仍在，召回顶多拿到略旧的结果，
  /// 不会因为一次异常就整库失去召回能力。
  Future<void> _markEmbeddingDirty(int noteId) async {
    await _db.customStatement(
      'UPDATE cards SET embedding_model_version = NULL WHERE note_id = ?',
      [noteId],
    );
  }

  @override
  Future<int> createClozeNote({
    required int deckId,
    required String text,
    List<String> tags = const [],
    String source = 'manual',
  }) async {
    final template = ClozeTemplate.parse(text);
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    return _db.transaction(() async {
      final noteId = await _db
          .into(_db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: NoteModelType.cloze.wire,
              fieldsJson: jsonEncode({'text': text}),
              tagsJson: Value(jsonEncode(tags)),
              source: source,
              createdAt: ms,
              updatedAt: ms,
            ),
          );
      var firstCardId = 0;
      for (final ord in template.ords) {
        final id = await _insertOrReviveClozeCard(
          noteId: noteId,
          deckId: deckId,
          ord: ord,
          now: ms,
        );
        if (firstCardId == 0) firstCardId = id;
      }
      return firstCardId;
    });
  }

  @override
  Future<void> updateClozeNote({
    required int cardId,
    required String text,
    List<String> tags = const [],
  }) async {
    final card = await findCard(cardId);
    if (card == null) return;
    final template = ClozeTemplate.parse(text);
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final active =
          await (_db.select(_db.cards)..where(
                (t) => t.noteId.equals(card.noteId) & t.deletedAt.isNull(),
              ))
              .get();
      final existingOrds = {for (final row in active) row.ord};
      final wanted = template.ords.toSet();
      // 空被删：对应卡片软删（日志与 FSRS 状态留在行上，回收站可整条恢复）。
      for (final row in active) {
        if (wanted.contains(row.ord)) continue;
        await (_db.update(_db.cards)..where((t) => t.id.equals(row.id))).write(
          CardsCompanion(deletedAt: Value(ms)),
        );
      }
      // 新增空：ord 对得上的卡保留 FSRS 状态，其余复活/新建。
      for (final ord in template.ords) {
        if (existingOrds.contains(ord)) continue;
        await _insertOrReviveClozeCard(
          noteId: card.noteId,
          deckId: card.deckId,
          ord: ord,
          now: ms,
        );
      }
      await (_db.update(
        _db.notes,
      )..where((t) => t.id.equals(card.noteId))).write(
        NotesCompanion(
          fieldsJson: Value(jsonEncode({'text': text})),
          tagsJson: Value(jsonEncode(tags)),
          updatedAt: Value(ms),
        ),
      );
      await _markEmbeddingDirty(card.noteId);
    });
  }

  @override
  Future<int> createChoiceNote({
    required int deckId,
    required String question,
    required List<String> options,
    required int answer,
    List<String> tags = const [],
    String source = 'manual',
  }) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    final fields = jsonEncode({
      'question': question,
      'options': options,
      'answer': answer,
    });
    return _db.transaction(() async {
      final noteId = await _db
          .into(_db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: NoteModelType.choice.wire,
              fieldsJson: fields,
              tagsJson: Value(jsonEncode(tags)),
              source: source,
              createdAt: ms,
              updatedAt: ms,
            ),
          );
      return _db
          .into(_db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: 0,
              state: CardState.newCard.value,
              due: ms,
            ),
          );
    });
  }

  @override
  Future<void> updateChoiceNote({
    required int cardId,
    required String question,
    required List<String> options,
    required int answer,
    List<String> tags = const [],
  }) async {
    final card = await findCard(cardId);
    if (card == null) return;
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(
        _db.notes,
      )..where((t) => t.id.equals(card.noteId))).write(
        NotesCompanion(
          fieldsJson: Value(
            jsonEncode({
              'question': question,
              'options': options,
              'answer': answer,
            }),
          ),
          tagsJson: Value(jsonEncode(tags)),
          updatedAt: Value(ms),
        ),
      );
      await _markEmbeddingDirty(card.noteId);
    });
  }

  /// §5.2：同 (note_id, ord) 若存在已软删行则复活它，避免墓碑堆积与唯一索引冲突。
  Future<int> _insertOrReviveClozeCard({
    required int noteId,
    required int deckId,
    required int ord,
    required int now,
  }) async {
    final rows =
        await (_db.select(_db.cards)..where(
              (t) =>
                  t.noteId.equals(noteId) &
                  t.ord.equals(ord) &
                  t.deletedAt.isNotNull(),
            ))
            .get();
    if (rows.isNotEmpty) {
      final row = rows.first;
      await (_db.update(_db.cards)..where((t) => t.id.equals(row.id))).write(
        CardsCompanion(
          deckId: Value(deckId),
          state: Value(CardState.newCard.value),
          stepIdx: const Value(0),
          stability: const Value(0),
          difficulty: const Value(0),
          fsrsVersion: const Value(null),
          due: Value(now),
          lastReview: const Value(null),
          reps: const Value(0),
          lapses: const Value(0),
          deletedAt: const Value(null),
        ),
      );
      return row.id;
    }
    return _db
        .into(_db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: ord,
            state: CardState.newCard.value,
            due: now,
          ),
        );
  }

  @override
  Future<void> softDeleteCard(int cardId) async {
    final card = await findCard(cardId);
    if (card == null) return;
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.update(_db.cards)..where((t) => t.noteId.equals(card.noteId)))
          .write(CardsCompanion(deletedAt: Value(ms)));
      await (_db.update(_db.notes)..where((t) => t.id.equals(card.noteId)))
          .write(NotesCompanion(deletedAt: Value(ms)));
    });
  }

  @override
  Future<CardStats> stats({
    required int deckId,
    required DateTime now,
    List<int>? deckIds,
  }) async {
    final scope = (deckIds == null || deckIds.isEmpty) ? [deckId] : deckIds;
    final rows = await _db
        .customSelect(
          '''
      SELECT
        COUNT(*) AS total,
        SUM(CASE WHEN due <= ? AND (buried_until IS NULL OR buried_until <= ?) THEN 1 ELSE 0 END) AS due,
        SUM(CASE WHEN state = 0 THEN 1 ELSE 0 END) AS new_cards,
        SUM(CASE WHEN state IN (1,3) THEN 1 ELSE 0 END) AS learning
       FROM cards
      WHERE deck_id IN ${deckScopePlaceholders(scope)}
        AND deleted_at IS NULL AND suspended = 0
      ''',
          variables: [
            Variable.withInt(now.millisecondsSinceEpoch),
            Variable.withInt(now.millisecondsSinceEpoch),
            for (final id in scope) Variable.withInt(id),
          ],
          readsFrom: {_db.cards},
        )
        .get();
    final row = rows.first;
    return CardStats(
      total: row.read<int?>('total') ?? 0,
      due: row.read<int?>('due') ?? 0,
      newCards: row.read<int?>('new_cards') ?? 0,
      learning: row.read<int?>('learning') ?? 0,
    );
  }

  @override
  Future<int> moveNote({required int noteId, required int newDeckId}) async {
    final noteRows = await (_db.select(
      _db.notes,
    )..where((t) => t.id.equals(noteId) & t.deletedAt.isNull())).get();
    if (noteRows.isEmpty) throw const MoveNoteError('笔记不存在或已删除');
    final note = noteRows.first;
    if (note.deckId == newDeckId) return 0;

    final target = await (_db.select(
      _db.decks,
    )..where((t) => t.id.equals(newDeckId) & t.deletedAt.isNull())).get();
    if (target.isEmpty) throw const MoveNoteError('目标科目不存在或已删除');

    // 会话占用：会话只记录 deck 与预留数，不记录具体卡；保守地拒绝「来源科目有进行中会话」。
    // 先按租约把已超时的会话置为 expired，避免强杀 App 留下的僵尸会话永久挡住移动。
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.customUpdate(
      'UPDATE review_sessions SET status = 2, finished_at = ? WHERE status = 0 AND expires_at <= ?',
      variables: [Variable.withInt(nowMs), Variable.withInt(nowMs)],
      updates: {_db.reviewSessions},
    );
    final active = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM review_sessions WHERE deck_id = ? AND status = 0',
          variables: [Variable.withInt(note.deckId)],
          readsFrom: {_db.reviewSessions},
        )
        .get();
    if (active.first.read<int>('c') > 0) {
      throw const MoveNoteError('来源科目有进行中的复习会话，请先结束复习再移动');
    }

    // 内容冲突：目标科目已存在同去重键的笔记时拒绝，避免制造重复内容。
    final fields = jsonDecode(note.fieldsJson) as Map<String, dynamic>;
    final key = _noteDedupeKey(note.modelType, fields);
    final existing = await (_db.select(
      _db.notes,
    )..where((t) => t.deckId.equals(newDeckId) & t.deletedAt.isNull())).get();
    for (final other in existing) {
      final otherFields = jsonDecode(other.fieldsJson) as Map<String, dynamic>;
      if (other.modelType == note.modelType &&
          _noteDedupeKey(other.modelType, otherFields) == key) {
        throw const MoveNoteError('目标科目里已有相同内容，未移动');
      }
    }

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    return _db.transaction(() async {
      await (_db.update(_db.notes)..where((t) => t.id.equals(noteId))).write(
        NotesCompanion(deckId: Value(newDeckId), updatedAt: Value(now)),
      );
      return _db.customUpdate(
        'UPDATE cards SET deck_id = ? WHERE note_id = ? AND deleted_at IS NULL',
        variables: [Variable.withInt(newDeckId), Variable.withInt(noteId)],
        updates: {_db.cards},
      );
    });
  }

  @override
  Future<int> buryNote({required int noteId}) async {
    final local = DateTime.now().toLocal();
    final tomorrow = DateTime(
      local.year,
      local.month,
      local.day,
    ).add(const Duration(days: 1));
    return _db.customUpdate(
      'UPDATE cards SET buried_until = ? WHERE note_id = ? AND deleted_at IS NULL',
      variables: [
        Variable.withInt(tomorrow.toUtc().millisecondsSinceEpoch),
        Variable.withInt(noteId),
      ],
      updates: {_db.cards},
    );
  }

  @override
  Future<int> unburyNote({required int noteId}) {
    return _db.customUpdate(
      'UPDATE cards SET buried_until = NULL WHERE note_id = ? AND deleted_at IS NULL',
      variables: [Variable.withInt(noteId)],
      updates: {_db.cards},
    );
  }

  @override
  Future<void> clearLeech(int cardId) async {
    await (_db.update(_db.cards)..where((t) => t.id.equals(cardId))).write(
      const CardsCompanion(leech: Value(0), suspended: Value(0)),
    );
  }

  /// v3.8 契约 §2.16：收藏 / 取消收藏。
  ///
  /// 只写 starred 一列。**刻意不动 due**：收藏不是「让它别到期」，
  /// 改 due 就等于偷偷改了调度。也不动 notes.updated_at —— 那是内容时间戳，
  /// 动了会让同步把这条笔记判成「本机更新过」而互相覆盖。
  @override
  Future<bool> toggleStar(int cardId) async {
    final rows = await (_db.select(
      _db.cards,
    )..where((t) => t.id.equals(cardId))).get();
    if (rows.isEmpty) return false;
    final next = rows.first.starred == 1 ? 0 : 1;
    await (_db.update(_db.cards)..where((t) => t.id.equals(cardId)))
        .write(CardsCompanion(starred: Value(next)));
    return next == 1;
  }

  String _noteDedupeKey(String modelType, Map<String, dynamic> fields) {
    if (fields.containsKey('text')) {
      return clozeDedupeKey((fields['text'] as String?) ?? '');
    }
    if (fields.containsKey('question')) {
      return choiceDedupeKey(
        question: (fields['question'] as String?) ?? '',
        options: ((fields['options'] as List?) ?? const []).cast<String>(),
      );
    }
    return dedupeKey(
      front: (fields['front'] as String?) ?? '',
      back: (fields['back'] as String?) ?? '',
    );
  }

  CardItem _mapCard(QueryRow row) {
    final fields =
        jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
    final tags = (jsonDecode(row.read<String>('tags_json')) as List)
        .cast<String>();
    final last = row.read<int?>('last_review');
    final buriedUntil = row.read<int?>('buried_until');
    final modelType = NoteModelType.fromWire(row.read<String>('model_type'));
    final ord = row.read<int>('ord');
    var front = (fields['front'] as String?) ?? '';
    var back = (fields['back'] as String?) ?? '';
    var clozeText = '';
    var choiceQuestion = '';
    var choiceOptions = const <String>[];
    var choiceAnswer = 0;
    CardTemplate? templateSnapshot;
    var templateValues = const <String, String>{};
    if (modelType == NoteModelType.custom) {
      // 自定义模板卡：从快照还原字段定义与值。
      final snapRaw = fields[DriftCardRepository._templateKey];
      if (snapRaw is Map) {
        templateSnapshot = CardTemplate.parse(
          0,
          jsonEncode(Map<String, dynamic>.from(snapRaw)),
        );
      }
      templateValues = {
        for (final entry in fields.entries)
          if (!entry.key.startsWith('_') && entry.value is String)
            entry.key: entry.value as String,
      };
      // 列表/复习页要显示的第一行文本。
      front =
          templateSnapshot?.fields
              .map((f) => templateValues[f.key] ?? '')
              .firstWhere((v) => v.trim().isNotEmpty, orElse: () => '') ??
          '';
      back =
          templateSnapshot?.fields.length != null &&
              templateSnapshot!.fields.length > 1
          ? (templateValues[templateSnapshot.fields[1].key] ?? '')
          : '';
    }
    if (modelType == NoteModelType.cloze) {
      clozeText = (fields['text'] as String?) ?? '';
      try {
        final template = ClozeTemplate.parse(clozeText);
        front = template.render(targetOrd: ord);
        back = template.render(targetOrd: ord, revealAll: true);
      } on ClozeParseException {
        // 备份恢复可能带进历史脏数据：退化为原文展示，不阻断列表。
        front = clozeText;
        back = clozeText;
      }
    } else if (modelType == NoteModelType.choice) {
      choiceQuestion = (fields['question'] as String?) ?? '';
      choiceOptions = ((fields['options'] as List?) ?? const []).cast<String>();
      choiceAnswer = (fields['answer'] as num?)?.toInt() ?? 0;
      front = choiceQuestion;
      final correct = choiceOptions.isEmpty
          ? ''
          : choiceOptions[choiceAnswer.clamp(0, choiceOptions.length - 1)];
      back = choiceOptions.isEmpty
          ? ''
          : '${choiceOptions.length} 个选项 · 答案：$correct';
    }
    return CardItem(
      id: row.read<int>('id'),
      noteId: row.read<int>('note_id'),
      deckId: row.read<int>('deck_id'),
      ord: ord,
      modelType: modelType,
      front: front,
      back: back,
      clozeText: clozeText,
      templateSnapshot: templateSnapshot,
      templateValues: templateValues,
      choiceQuestion: choiceQuestion,
      choiceOptions: choiceOptions,
      choiceAnswer: choiceAnswer,
      buriedUntil: buriedUntil == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(buriedUntil, isUtc: true),
      leech: row.read<int>('leech') == 1,
      suspended: row.read<int>('suspended') == 1,
      starred: row.read<int>('starred') == 1,
      tags: tags,
      state: CardState.fromValue(row.read<int>('state')),
      stepIdx: row.read<int>('step_idx'),
      stability: row.read<double>('stability'),
      difficulty: row.read<double>('difficulty'),
      due: DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('due'),
        isUtc: true,
      ),
      lastReview: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last, isUtc: true),
      reps: row.read<int>('reps'),
      lapses: row.read<int>('lapses'),
    );
  }

  /// 供导入去重使用：返回当前 Deck 已存在的去重键集合。
  @override
  Future<Set<String>> existingDedupeKeys(int deckId, {List<int>? deckIds}) async {
    final scope = (deckIds == null || deckIds.isEmpty) ? [deckId] : deckIds;
    final rows = await _db
        .customSelect(
          '''
      SELECT n.fields_json AS fields_json
        FROM notes n
       WHERE n.deck_id IN ${deckScopePlaceholders(scope)}
         AND n.deleted_at IS NULL
      ''',
          variables: [for (final id in scope) Variable.withInt(id)],
          readsFrom: {_db.notes},
        )
        .get();
    final keys = <String>{};
    for (final row in rows) {
      final fields =
          jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
      // 自定义模板卡：按模板快照的字段顺序算键。
      // 不加这一段的话，导入时会把它当成「新内容」，重复入库。
      final snapshot = fields[_templateKey];
      if (snapshot is Map) {
        final order = <String>[
          for (final f in (snapshot['fields'] as List?) ?? const [])
            if (f is Map && f['key'] is String) f['key'] as String,
        ];
        keys.add(templateDedupeKey(fieldKeys: order, fields: fields));
        continue;
      }
      if (fields.containsKey('text')) {
        keys.add(clozeDedupeKey((fields['text'] as String?) ?? ''));
        continue;
      }
      if (fields.containsKey('question')) {
        keys.add(
          choiceDedupeKey(
            question: (fields['question'] as String?) ?? '',
            options: ((fields['options'] as List?) ?? const []).cast<String>(),
          ),
        );
        continue;
      }
      keys.add(
        dedupeKey(
          front: (fields['front'] as String?) ?? '',
          back: (fields['back'] as String?) ?? '',
        ),
      );
    }
    return keys;
  }
  // ── 自定义模板卡（v3.1）─────────────────────────────────────────

  /// fields_json 里存模板快照用的键。
  ///
  /// 为什么把模板**整份**存进每张卡：模板在 app_settings 里可被改、被删。
  /// 只存名字的话，模板一改历史卡片就渲染错，模板一删卡片直接空白。
  /// 快照让「当时的它」永远可还原，代价是每张卡多几百字节。
  static const _templateKey = '_template';

  Map<String, dynamic> _templateFieldsJson(
    CardTemplate template,
    Map<String, String> fields,
  ) => {
    for (final field in template.fields)
      field.key: (fields[field.key] ?? '').trim(),
    _templateKey: template.toJson(),
  };

  @override
  Future<int> createTemplateCard({
    required int deckId,
    required CardTemplate template,
    required Map<String, String> fields,
    List<String> tags = const [],
    String source = 'manual',
  }) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    return _db.transaction(() async {
      final noteId = await _db
          .into(_db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: NoteModelType.custom.wire,
              fieldsJson: jsonEncode(_templateFieldsJson(template, fields)),
              tagsJson: Value(jsonEncode(tags)),
              source: source,
              createdAt: ms,
              updatedAt: ms,
            ),
          );
      return _db
          .into(_db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: 0,
              state: CardState.newCard.value,
              due: ms,
              fsrsVersion: const Value(null),
            ),
          );
    });
  }

  @override
  Future<void> updateTemplateCard({
    required int cardId,
    required CardTemplate template,
    required Map<String, String> fields,
    List<String> tags = const [],
  }) async {
    final ms = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT note_id FROM cards WHERE id = ?',
            variables: [Variable.withInt(cardId)],
          )
          .get();
      if (rows.isEmpty) throw StateError('卡片不存在');
      final noteId = rows.first.read<int>('note_id');
      await _db.customStatement(
        'UPDATE notes SET fields_json = ?, tags_json = ?, updated_at = ? WHERE id = ?',
        [
          jsonEncode(_templateFieldsJson(template, fields)),
          jsonEncode(tags),
          ms,
          noteId,
        ],
      );
      // 模板卡也是卡片：字段/标签变了同样要让向量过期，否则旧向量继续被召回。
      await _markEmbeddingDirty(noteId);
    });
  }

  @override
  Future<int> countCardsUsingTemplate(String templateName) async {
    final rows = await _db
        .customSelect(
          "SELECT fields_json FROM notes WHERE model_type = 'custom' AND deleted_at IS NULL",
          readsFrom: {_db.notes},
        )
        .get();
    var count = 0;
    for (final row in rows) {
      final raw = row.read<String>('fields_json');
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final snap = decoded[_templateKey];
        if (snap is! Map) continue;
        if (snap['name'] == templateName) count++;
      } on FormatException {
        continue;
      }
    }
    return count;
  }
}
