import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';
import '../../core/format.dart';
import '../cards/dedupe.dart';
import '../cards/media_store.dart';
import '../review/review_repository_impl.dart';
import 'backup_models.dart';

/// §10 合并式恢复：ID 全链路重映射、同名科目合并、去重跳过、
/// review_logs 重映射（缺失映射置 NULL 归档）、daily_counters 按 §10.2 合并。
class RestoreService {
  RestoreService(this._db, {this.media});

  final AppDatabase _db;

  /// format 4 的备份包里带图片；不带图（旧包 / 同步包）时这里是 null 也能正常恢复。
  final MediaStore? media;

  static const _uiOnlySettings = {
    'theme_mode',
    'font_scale',
    'reduced_motion',
    'seeded_version',
  };

  /// 把备份包里的图片按原文件名落回私有目录。
  ///
  /// 库里存的是 `media:<name>`，名字对上就生效，不需要重算 hash、也不需要改写 JSON。
  /// 文件写在事务外：它幂等（已存在就跳过），失败也不该把整次恢复回滚成半成品。
  Future<int> restoreMedia(Map<String, Uint8List> files) async {
    final store = media;
    if (store == null || files.isEmpty) return 0;
    var written = 0;
    for (final entry in files.entries) {
      await store.writeNamed(entry.key, entry.value);
      written++;
    }
    return written;
  }

  /// 只做校验与预览，不写库。
  Future<RestorePreview> preview(
    Map<String, dynamic> json, {
    DateTime? now,
  }) async {
    final manifest = _validate(json);
    final result = await _run(
      json,
      manifest,
      now ?? DateTime.now().toUtc(),
      dryRun: true,
    );
    return RestorePreview(
      manifest: manifest,
      warnings: result.warnings,
      decksNew: result.decksNew,
      decksMerged: result.decksMerged,
      notesAccepted: result.notesInserted,
      notesSkippedDuplicate: result.notesSkipped,
      cardsAccepted: result.cardsInserted,
      logsAccepted: result.logsInserted,
      logsOrphaned: result.logsOrphaned,
      countersMerged: result.countersMerged,
      countersInserted: result.countersInserted,
      aiSessionsInserted: result.aiSessionsInserted,
      aiSessionsSkipped: result.aiSessionsSkipped,
      aiMessagesInserted: result.aiMessagesInserted,
      aiMemoriesInserted: result.aiMemoriesInserted,
      aiDraftsInserted: result.aiDraftsInserted,
    );
  }

  /// 全量恢复：先按 §10.1 归还本地 active 会话预留，再在单个事务里完成映射与写入。
  Future<RestoreReport> apply(
    Map<String, dynamic> json, {
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now().toUtc();
    final manifest = _validate(json);
    // forceAll：恢复会用备份的计数器整表覆盖本地账本，本地预留必须全部
    // 归还——留着一个"活跃"却对不上账本的会话，之后归还会把额度减成负数。
    await DriftReviewRepository(
      _db,
    ).closeAllActiveSessions(now: at, forceAll: true);
    late RestoreReport report;
    await _db.transaction(() async {
      final result = await _run(json, manifest, at, dryRun: false);
      report = result.toReport();
    });
    return report;
  }

  BackupManifest _validate(Map<String, dynamic> json) {
    final format = json['format'] as String? ?? '';
    if (!format.startsWith('paper_space.backup')) {
      throw const FormatException('不是纸间的备份文件');
    }
    final manifest = BackupManifest.parse(json);
    if (manifest.formatVersion > backupFormatVersion) {
      throw FormatException(
        '备份来自更新的版本（format ${manifest.formatVersion}），请先升级 App',
      );
    }
    if (manifest.schemaVersion > backupSchemaVersion) {
      throw FormatException(
        '备份 schema ${manifest.schemaVersion} 高于当前 $backupSchemaVersion，拒绝导入',
      );
    }
    return manifest;
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> json, String table) {
    final raw = json[table];
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map<String, dynamic>) row,
    ];
  }

  Future<_RunResult> _run(
    Map<String, dynamic> json,
    BackupManifest manifest,
    DateTime now, {
    required bool dryRun,
  }) async {
    final warnings = <String>[];
    final anomalies = <String>[];
    if (manifest.isLegacy) {
      warnings.add('旧格式备份（无 manifest）：跳过行数校验，按 schema 1 处理');
    } else {
      if (manifest.exportedAt != null) {
        warnings.add('导出时间：${manifest.exportedAt!.toLocal()}');
      }
      if (manifest.fsrsEngine.isNotEmpty &&
          !manifest.fsrsEngine.contains('FSRS-6')) {
        warnings.add('备份引擎为「${manifest.fsrsEngine}」，与本机 FSRS-6 不同');
      }
      for (final entry in manifest.tables.entries) {
        final actual = _rows(json, entry.key).length;
        if (actual != entry.value) {
          warnings.add(
            '表 ${entry.key} 行数不符：manifest=${entry.value}，实际=$actual',
          );
        }
      }
    }

    final backupDecks = _rows(json, 'decks');
    final backupNotes = _rows(json, 'notes');
    final backupCards = _rows(json, 'cards');
    final backupLogs = _rows(json, 'review_logs');
    final backupCounters = _rows(json, 'daily_counters');
    final backupSettings = _rows(json, 'app_settings');
    // format 3 才有 AI 表；format 2 的包这里全为空，走同一套代码即可。
    final backupAiSessions = _rows(json, 'ai_sessions');
    final backupAiMessages = _rows(json, 'ai_messages');
    final backupAiMemories = _rows(json, 'ai_memories');
    final backupAiDrafts = _rows(json, 'ai_drafts');

    // 本地同名科目（未删除）
    final localDecks = await _db
        .customSelect('SELECT id, name FROM decks WHERE deleted_at IS NULL')
        .get();
    final localDeckByName = <String, int>{
      for (final row in localDecks)
        row.read<String>('name'): row.read<int>('id'),
    };

    final deckMap = <int, int>{};
    var decksNew = 0;
    var decksMerged = 0;
    final skippedDeckIds = <int>{};
    // v3.3：父科目 id 要等全部科目落库后才映射得到（子可能先于父出现），
    // 所以先只记「这个新 id 原本挂在谁下面」，第二遍再补 parent_id。
    final pendingParents = <int, int>{};
    for (final row in backupDecks) {
      final oldId = _int(row, 'id');
      if (oldId == null) continue;
      if (_int(row, 'deleted_at') != null) {
        skippedDeckIds.add(oldId);
        continue;
      }
      final name = _str(row, 'name') ?? '未命名科目';
      final existing = localDeckByName[name];
      if (existing != null) {
        deckMap[oldId] = existing;
        decksMerged++;
        warnings.add('同名科目「$name」已合并到现有科目（保留本地参数）');
        if (!dryRun) {
          final incoming = _str(row, 'config_json') ?? '{}';
          final localRow = await _db
              .customSelect(
                'SELECT config_json FROM decks WHERE id = ?',
                variables: [Variable.withInt(existing)],
                readsFrom: {_db.decks},
              )
              .getSingle();
          if (localRow.read<String>('config_json') == '{}' &&
              incoming != '{}') {
            await _db.customStatement(
              'UPDATE decks SET config_json = ? WHERE id = ?',
              [incoming, existing],
            );
          }
        }
      } else if (dryRun) {
        deckMap[oldId] = -oldId; // 占位：预演时无需真实 id
        decksNew++;
        localDeckByName[name] = -oldId;
      } else {
        final newId = await _db
            .into(_db.decks)
            .insert(
              DecksCompanion.insert(
                name: name,
                createdAt:
                    _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
                configJson: Value(_str(row, 'config_json') ?? '{}'),
                deletedAt: const Value(null),
              ),
            );
        deckMap[oldId] = newId;
        localDeckByName[name] = newId;
        decksNew++;
        final oldParent = _int(row, 'parent_id');
        if (oldParent != null) pendingParents[newId] = oldParent;
      }
    }

    // 第二遍：把父科目 id 映射到本机 id。父没被导入（已删/缺失）的子科目
    // 留在顶层——contract 只允许 2 层，孤儿挂在根上比画不出来强。
    if (!dryRun) {
      for (final entry in pendingParents.entries) {
        final newParent = deckMap[entry.value];
        if (newParent == null || newParent < 0) continue;
        await _db.customStatement(
          'UPDATE decks SET parent_id = ? WHERE id = ?',
          [newParent, entry.key],
        );
      }
    }

    // 现有笔记的去重键（按科目）
    final existingKeysByDeck = <int, Set<String>>{};
    Future<Set<String>> keysOf(int deckId) async {
      final cached = existingKeysByDeck[deckId];
      if (cached != null) return cached;
      final rows = await _db
          .customSelect(
            'SELECT fields_json FROM notes WHERE deck_id = ? AND deleted_at IS NULL',
            variables: [Variable.withInt(deckId)],
            readsFrom: {_db.notes},
          )
          .get();
      final keys = <String>{};
      for (final row in rows) {
        final fields =
            jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
        if (fields.containsKey('text')) {
          keys.add(clozeDedupeKey((fields['text'] as String?) ?? ''));
        } else if (fields.containsKey('question')) {
          keys.add(
            choiceDedupeKey(
              question: (fields['question'] as String?) ?? '',
              options: ((fields['options'] as List?) ?? const [])
                  .cast<String>(),
            ),
          );
        } else {
          keys.add(
            dedupeKey(
              front: (fields['front'] as String?) ?? '',
              back: (fields['back'] as String?) ?? '',
            ),
          );
        }
      }
      existingKeysByDeck[deckId] = keys;
      return keys;
    }

    final noteMap = <int, int>{};
    final cardMap = <int, int>{};
    var notesInserted = 0;
    var notesSkipped = 0;
    var cardsInserted = 0;
    var cardsSkipped = 0;

    final acceptedNoteIds = <int>{};
    for (final row in backupNotes) {
      final oldNoteId = _int(row, 'id');
      final oldDeckId = _int(row, 'deck_id');
      if (oldNoteId == null || oldDeckId == null) continue;
      if (_int(row, 'deleted_at') != null) {
        notesSkipped++;
        continue;
      }
      final newDeckId = deckMap[oldDeckId];
      if (newDeckId == null) {
        notesSkipped++;
        anomalies.add('笔记 #$oldNoteId 的科目缺失，已跳过');
        continue;
      }
      final fields =
          jsonDecode(_str(row, 'fields_json') ?? '{}') as Map<String, dynamic>;
      final key = fields.containsKey('text')
          ? clozeDedupeKey((fields['text'] as String?) ?? '')
          : fields.containsKey('question')
          ? choiceDedupeKey(
              question: (fields['question'] as String?) ?? '',
              options: ((fields['options'] as List?) ?? const [])
                  .cast<String>(),
            )
          : dedupeKey(
              front: (fields['front'] as String?) ?? '',
              back: (fields['back'] as String?) ?? '',
            );
      final keys = await keysOf(newDeckId);
      if (!keys.add(key)) {
        notesSkipped++;
        continue;
      }
      if (dryRun) {
        noteMap[oldNoteId] = -oldNoteId;
        acceptedNoteIds.add(oldNoteId);
        notesInserted++;
        continue;
      }
      final newNoteId = await _db
          .into(_db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: newDeckId,
              modelType: _str(row, 'model_type') ?? 'basic',
              fieldsJson: _str(row, 'fields_json') ?? '{}',
              tagsJson: Value(_str(row, 'tags_json') ?? '[]'),
              source: _str(row, 'source') ?? 'restore',
              uid: Value(_str(row, 'uid') ?? const Uuid().v4()),
              deletedAt: const Value(null),
              createdAt: _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
              updatedAt: _int(row, 'updated_at') ?? now.millisecondsSinceEpoch,
            ),
          );
      noteMap[oldNoteId] = newNoteId;
      acceptedNoteIds.add(oldNoteId);
      notesInserted++;
    }

    for (final row in backupCards) {
      final oldCardId = _int(row, 'id');
      final oldNoteId = _int(row, 'note_id');
      if (oldCardId == null || oldNoteId == null) continue;
      if (_int(row, 'deleted_at') != null) {
        cardsSkipped++;
        continue;
      }
      final newNoteId = noteMap[oldNoteId];
      final newDeckId = deckMap[_int(row, 'deck_id') ?? -1];
      if (newNoteId == null ||
          newDeckId == null ||
          !acceptedNoteIds.contains(oldNoteId)) {
        cardsSkipped++;
        continue;
      }
      if (dryRun) {
        cardMap[oldCardId] = -oldCardId;
        cardsInserted++;
        continue;
      }
      final newCardId = await _db
          .into(_db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: newNoteId,
              deckId: newDeckId,
              ord: _int(row, 'ord') ?? 0,
              state: _int(row, 'state') ?? 0,
              due: _int(row, 'due') ?? now.millisecondsSinceEpoch,
              stepIdx: Value(_int(row, 'step_idx') ?? 0),
              stability: Value(_double(row, 'stability') ?? 0),
              difficulty: Value(_double(row, 'difficulty') ?? 0),
              fsrsVersion: Value(_str(row, 'fsrs_version')),
              lastReview: Value(_int(row, 'last_review')),
              reps: Value(_int(row, 'reps') ?? 0),
              lapses: Value(_int(row, 'lapses') ?? 0),
              suspended: Value(_int(row, 'suspended') ?? 0),
              buriedUntil: Value(_int(row, 'buried_until')),
              leech: Value(_int(row, 'leech') ?? 0),
              // v3.8 format 5：旧包没有这一列，取 0（未收藏）。
              starred: Value(_int(row, 'starred') ?? 0),
              deletedAt: const Value(null),
            ),
          );
      cardMap[oldCardId] = newCardId;
      cardsInserted++;
    }

    var logsInserted = 0;
    var logsOrphaned = 0;
    for (final row in backupLogs) {
      final oldCardId = _int(row, 'card_id');
      int? newCardId;
      if (oldCardId == null) {
        newCardId = null;
      } else {
        newCardId = cardMap[oldCardId];
        if (newCardId == null) {
          logsOrphaned++;
        }
      }
      if (dryRun) {
        logsInserted++;
        continue;
      }
      await _db
          .into(_db.reviewLogs)
          .insert(
            ReviewLogsCompanion.insert(
              cardId: Value(newCardId),
              grade: _int(row, 'grade') ?? 3,
              reviewedAt:
                  _int(row, 'reviewed_at') ?? now.millisecondsSinceEpoch,
              reviewedLocalDate:
                  _str(row, 'reviewed_local_date') ?? localDateKey(now),
              fsrsVersion: _str(row, 'fsrs_version') ?? '6',
              stateBefore: _int(row, 'state_before') ?? 0,
              stateAfter: _int(row, 'state_after') ?? 0,
              elapsedMs: _int(row, 'elapsed_ms') ?? 0,
              elapsedDays: _double(row, 'elapsed_days') ?? 0,
              scheduledDays: Value(_double(row, 'scheduled_days')),
              intervalBeforeMs: Value(_int(row, 'interval_before_ms')),
              stabilityAfter: _double(row, 'stability_after') ?? 0,
              difficultyAfter: _double(row, 'difficulty_after') ?? 0,
            ),
          );
      logsInserted++;
    }

    // §10.2 计数器合并
    final today = localDateKey(now);
    var countersMerged = 0;
    var countersInserted = 0;
    for (final row in backupCounters) {
      final date = _str(row, 'date_local');
      final oldDeckId = _int(row, 'deck_id');
      if (date == null || oldDeckId == null) continue;
      final newDeckId = deckMap[oldDeckId];
      if (newDeckId == null) continue;
      final bNew = _int(row, 'new_count') ?? 0;
      final bReview = _int(row, 'review_count') ?? 0;

      final localRows = await _db
          .customSelect(
            'SELECT * FROM daily_counters WHERE date_local = ? AND deck_id = ?',
            variables: [Variable.withString(date), Variable.withInt(newDeckId)],
            readsFrom: {_db.dailyCounters},
          )
          .get();

      int mergedNew = bNew;
      int mergedReview = bReview;
      if (localRows.isNotEmpty) {
        final local = localRows.first;
        final lNew = local.read<int>('new_count');
        final lReview = local.read<int>('review_count');
        mergedNew = lNew > bNew ? lNew : bNew;
        mergedReview = lReview > bReview ? lReview : bReview;
        countersMerged++;
      } else {
        countersInserted++;
      }
      // 同日/历史/未来 一律保留（审计），预留列归零；当日限额只看今天这行。
      if (!dryRun) {
        await _db.customStatement(
          '''
          INSERT INTO daily_counters (date_local, deck_id, new_count, review_count, reserved_review, reserved_new)
          VALUES (?, ?, ?, ?, 0, 0)
          ON CONFLICT(date_local, deck_id) DO UPDATE SET
            new_count = excluded.new_count,
            review_count = excluded.review_count,
            reserved_review = 0,
            reserved_new = 0
          ''',
          [date, newDeckId, mergedNew, mergedReview],
        );
      }
      if (date == today) {
        warnings.add(
          '今日计数器按 max 合并（科目 #$newDeckId）：新卡 $mergedNew、复习 $mergedReview',
        );
      }
    }

    // ── format 3：AI 四张表 ─────────────────────────────────────────────
    // 策略：会话按标题+创建时间去重（同一份备份恢复两次不会翻倍），
    // 消息/记忆/草稿按「所属会话是否被接受」决定去留，ID 全部重映射。
    // AI 草稿的 importedCardId 也要跟着 cardMap 改写，否则会指向别的卡。
    final aiSessionMap = <int, int>{};
    var aiSessionsInserted = 0;
    var aiSessionsSkipped = 0;

    if (backupAiSessions.isNotEmpty) {
      final localSessions = await _db
          .customSelect(
            'SELECT id, title, created_at FROM ai_sessions WHERE deleted_at IS NULL',
            readsFrom: {_db.aiSessions},
          )
          .get();
      final existing = <String>{
        for (final row in localSessions)
          '${row.read<String>('title')}@${row.read<int>('created_at')}',
      };
      for (final row in backupAiSessions) {
        final oldId = _int(row, 'id');
        if (oldId == null) continue;
        if (_int(row, 'deleted_at') != null) {
          aiSessionsSkipped++;
          continue;
        }
        final title = _str(row, 'title') ?? '新会话';
        final createdAt = _int(row, 'created_at') ?? now.millisecondsSinceEpoch;
        final signature = '$title@$createdAt';
        if (!existing.add(signature)) {
          aiSessionsSkipped++;
          continue;
        }
        if (dryRun) {
          aiSessionMap[oldId] = -oldId;
          aiSessionsInserted++;
          continue;
        }
        final newId = await _db
            .into(_db.aiSessions)
            .insert(
              AiSessionsCompanion.insert(
                title: Value(title),
                kind: Value(_str(row, 'kind') ?? 'thread'),
                prompt: Value(_str(row, 'prompt') ?? ''),
                model: Value(_str(row, 'model') ?? ''),
                createdAt: createdAt,
                updatedAt: _int(row, 'updated_at') ?? createdAt,
              ),
            );
        aiSessionMap[oldId] = newId;
        aiSessionsInserted++;
      }
    }

    var aiMessagesInserted = 0;
    for (final row in backupAiMessages) {
      final oldSessionId = _int(row, 'session_id');
      final newSessionId = oldSessionId == null
          ? null
          : aiSessionMap[oldSessionId];
      // 会话没被接受（重复/已删）时，它的消息一起跳过，避免孤儿行。
      if (newSessionId == null) continue;
      if (dryRun) {
        aiMessagesInserted++;
        continue;
      }
      // cited_card_ids 是 JSON 数组，按 cardMap 重映射到新卡 id。
      final rawCited = _str(row, 'cited_card_ids') ?? '[]';
      var cited = '[]';
      try {
        final parsed = jsonDecode(rawCited);
        if (parsed is List) {
          final mapped = <int>[
            for (final id in parsed)
              if (id is num && cardMap[id.toInt()] != null)
                cardMap[id.toInt()]!,
          ];
          cited = jsonEncode(mapped);
        }
      } on FormatException {
        cited = '[]';
      }
      await _db
          .into(_db.aiMessages)
          .insert(
            AiMessagesCompanion.insert(
              sessionId: newSessionId,
              role: _str(row, 'role') ?? 'user',
              content: _str(row, 'content') ?? '',
              citedCardIds: Value(cited),
              trimmed: Value(_int(row, 'trimmed') ?? 0),
              createdAt: _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
            ),
          );
      aiMessagesInserted++;
    }

    var aiMemoriesInserted = 0;
    for (final row in backupAiMemories) {
      final scope = _str(row, 'scope') ?? 'global';
      int? newSessionId;
      if (scope == 'session') {
        final oldSessionId = _int(row, 'session_id');
        newSessionId = oldSessionId == null ? null : aiSessionMap[oldSessionId];
        // 会话级记忆必须挂在有效会话上，否则会变成看不见的孤儿行。
        if (newSessionId == null) continue;
      }
      if (dryRun) {
        aiMemoriesInserted++;
        continue;
      }
      await _db
          .into(_db.aiMemories)
          .insert(
            AiMemoriesCompanion.insert(
              scope: scope,
              sessionId: Value(newSessionId),
              title: _str(row, 'title') ?? '记忆',
              content: _str(row, 'content') ?? '',
              enabled: Value(_int(row, 'enabled') ?? 1),
              createdAt: _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
              updatedAt: _int(row, 'updated_at') ?? now.millisecondsSinceEpoch,
            ),
          );
      aiMemoriesInserted++;
    }

    var aiDraftsInserted = 0;
    for (final row in backupAiDrafts) {
      final oldSessionId = _int(row, 'session_id');
      final oldDeckId = _int(row, 'deck_id');
      final oldImportedCardId = _int(row, 'imported_card_id');
      if (dryRun) {
        aiDraftsInserted++;
        continue;
      }
      await _db
          .into(_db.aiDrafts)
          .insert(
            AiDraftsCompanion.insert(
              front: _str(row, 'front') ?? '',
              back: _str(row, 'back') ?? '',
              tagsJson: Value(_str(row, 'tags_json') ?? '[]'),
              // schema 5 之前的老草稿没有这两列：回落成 basic + 空 fields，
              // 读回时由 AiRepository 用 front/back 兜底。
              modelType: Value(_str(row, 'model_type') ?? 'basic'),
              fieldsJson: Value(_str(row, 'fields_json') ?? '{}'),
              sessionId: Value(
                oldSessionId == null ? null : aiSessionMap[oldSessionId],
              ),
              // messageId 无法跨库对齐（消息不按原 id 落库），置空即可，不影响使用。
              messageId: const Value(null),
              deckId: Value(oldDeckId == null ? null : deckMap[oldDeckId]),
              // 已入库标记跟着卡片映射走；目标卡没恢复成功就回到「待审」状态。
              importedCardId: Value(
                oldImportedCardId == null ? null : cardMap[oldImportedCardId],
              ),
              createdAt: _int(row, 'created_at') ?? now.millisecondsSinceEpoch,
            ),
          );
      aiDraftsInserted++;
    }

    // 设置：只补缺失键，不覆盖本地 UI 偏好；current_deck_id 按映射改写
    var settingsApplied = 0;
    final localSettings = await _db.select(_db.appSettings).get();
    final localKeys = {for (final row in localSettings) row.key: row.value};
    for (final row in backupSettings) {
      final key = _str(row, 'key');
      var value = _str(row, 'value');
      if (key == null || value == null) continue;
      if (_uiOnlySettings.contains(key) ||
          backupExcludedSettingKeys.contains(key)) {
        continue;
      }
      if (key == 'current_deck_id') {
        final oldDeckId = int.tryParse(value);
        final mapped = oldDeckId == null ? null : deckMap[oldDeckId];
        if (mapped == null || localKeys.containsKey('current_deck_id')) {
          continue;
        }
        value = mapped.toString();
      }
      if (localKeys.containsKey(key)) continue;
      if (!dryRun) {
        await _db
            .into(_db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(key: key, value: value),
            );
      }
      settingsApplied++;
    }

    return _RunResult(
      warnings: warnings,
      anomalies: anomalies,
      decksNew: decksNew,
      decksMerged: decksMerged,
      notesInserted: notesInserted,
      notesSkipped: notesSkipped,
      cardsInserted: cardsInserted,
      cardsSkipped: cardsSkipped,
      logsInserted: logsInserted,
      logsOrphaned: logsOrphaned,
      countersMerged: countersMerged,
      countersInserted: countersInserted,
      settingsApplied: settingsApplied,
      aiSessionsInserted: aiSessionsInserted,
      aiSessionsSkipped: aiSessionsSkipped,
      aiMessagesInserted: aiMessagesInserted,
      aiMemoriesInserted: aiMemoriesInserted,
      aiDraftsInserted: aiDraftsInserted,
    );
  }

  int? _int(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  double? _double(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is num) return value.toDouble();
    return null;
  }

  String? _str(Map<String, dynamic> row, String key) {
    final value = row[key];
    return value is String ? value : null;
  }
}

class _RunResult {
  const _RunResult({
    required this.warnings,
    required this.anomalies,
    required this.decksNew,
    required this.decksMerged,
    required this.notesInserted,
    required this.notesSkipped,
    required this.cardsInserted,
    required this.cardsSkipped,
    required this.logsInserted,
    required this.logsOrphaned,
    required this.countersMerged,
    required this.countersInserted,
    required this.settingsApplied,
    this.aiSessionsInserted = 0,
    this.aiSessionsSkipped = 0,
    this.aiMessagesInserted = 0,
    this.aiMemoriesInserted = 0,
    this.aiDraftsInserted = 0,
  });

  final List<String> warnings;
  final List<String> anomalies;
  final int decksNew;
  final int decksMerged;
  final int notesInserted;
  final int notesSkipped;
  final int cardsInserted;
  final int cardsSkipped;
  final int logsInserted;
  final int logsOrphaned;
  final int countersMerged;
  final int countersInserted;
  final int settingsApplied;

  /// format 3 的 AI 数据（旧包恒为 0）。
  final int aiSessionsInserted;
  final int aiSessionsSkipped;
  final int aiMessagesInserted;
  final int aiMemoriesInserted;
  final int aiDraftsInserted;

  RestoreReport toReport() => RestoreReport(
    decksNew: decksNew,
    decksMerged: decksMerged,
    notesInserted: notesInserted,
    notesSkipped: notesSkipped,
    cardsInserted: cardsInserted,
    cardsSkipped: cardsSkipped,
    logsInserted: logsInserted,
    logsOrphaned: logsOrphaned,
    countersUpserted: countersMerged + countersInserted,
    settingsApplied: settingsApplied,
    aiSessionsInserted: aiSessionsInserted,
    aiSessionsSkipped: aiSessionsSkipped,
    aiMessagesInserted: aiMessagesInserted,
    aiMemoriesInserted: aiMemoriesInserted,
    aiDraftsInserted: aiDraftsInserted,
    anomalies: anomalies,
  );
}
