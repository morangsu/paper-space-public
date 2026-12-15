import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Decks,
    Notes,
    Cards,
    ReviewLogs,
    DailyCounters,
    ReviewSessions,
    AppSettings,
    // schema v4（阶段④）：AI 五张表。
    AiSessions,
    AiMessages,
    AiMemories,
    AiDrafts,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      // §5.1：唯一性只约束活跃卡，允许已软删卡占用同一 (note_id, ord)。
      await customStatement(
        'CREATE UNIQUE INDEX idx_cards_note_ord_active ON cards(note_id, ord) '
        'WHERE deleted_at IS NULL',
      );
      await customStatement(
        'CREATE INDEX idx_cards_deck_due ON cards(deck_id, due)',
      );
      await customStatement('CREATE INDEX idx_cards_due ON cards(due)');
      await customStatement('CREATE INDEX idx_notes_deck ON notes(deck_id)');
      await customStatement(
        'CREATE INDEX idx_logs_card ON review_logs(card_id)',
      );
      await customStatement(
        'CREATE INDEX idx_sessions_expiry ON review_sessions(status, expires_at)',
      );
    },
    onUpgrade: (m, from, to) async {
      // v2（附录 G）：bury / leech 两列。只加列，旧行取默认值（未埋藏、非 leech）。
      if (from < 2) {
        await m.addColumn(cards, cards.buriedUntil);
        await m.addColumn(cards, cards.leech);
      }
      // v3（附录 I）：notes.uid —— 跨设备稳定标识，供双向同步认「同一篇笔记」。
      // 旧行 uid 为 NULL，由 beforeOpen 里的 backfillNoteUids 补写。
      if (from < 3) {
        await m.addColumn(notes, notes.uid);
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_notes_uid ON notes(uid) WHERE uid IS NOT NULL',
        );
      }
      // v4（阶段④）：AI 四张表。纯新增，不动已有表，旧备份仍可恢复。
      if (from < 4) {
        await m.createTable(aiSessions);
        await m.createTable(aiMessages);
        await m.createTable(aiMemories);
        await m.createTable(aiDrafts);
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_ai_messages_session '
          'ON ai_messages(session_id, created_at)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_ai_memories_scope ON ai_memories(scope, session_id)',
        );
      }
      // v5（阶段④）：AI 草稿支持卡型（basic / cloze / choice）。
      // 旧行落 basic 默认值，fields_json 为空对象，由回填补成 {front,back}。
      if (from < 5) {
        await m.addColumn(aiDrafts, aiDrafts.modelType);
        await m.addColumn(aiDrafts, aiDrafts.fieldsJson);
      }
      // v6（v3.0.1）：混合复习。review_sessions.deck_id 从 NOT NULL 外键
      // 改成可空（NULL = 混合），并新增按科目的预留拆分列。
      //
      // SQLite 不能就地放松列约束，只能重建表：建新表 → 拷数据 → 删旧表 → 改名。
      // 这张表是本地租约数据（不进备份、不同步），重建代价可忽略；
      // 拷数据期间外键暂时关掉，否则删旧表会撞引用。
      if (from < 6) {
        await customStatement('PRAGMA foreign_keys = OFF');
        await customStatement('''
          CREATE TABLE review_sessions_new (
            id TEXT NOT NULL PRIMARY KEY,
            deck_id INTEGER NULL REFERENCES decks(id),
            reserved_by_deck TEXT NULL,
            date_local TEXT NOT NULL,
            started_at INTEGER NOT NULL,
            expires_at INTEGER NOT NULL,
            status INTEGER NOT NULL,
            reserved_review INTEGER NOT NULL,
            reserved_new INTEGER NOT NULL,
            finished_at INTEGER NULL
          )
        ''');
        await customStatement(
          'INSERT INTO review_sessions_new '
          '(id, deck_id, date_local, started_at, expires_at, status, '
          ' reserved_review, reserved_new, finished_at) '
          'SELECT id, deck_id, date_local, started_at, expires_at, status, '
          '       reserved_review, reserved_new, finished_at FROM review_sessions',
        );
        await customStatement('DROP TABLE review_sessions');
        await customStatement(
          'ALTER TABLE review_sessions_new RENAME TO review_sessions',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_sessions_expiry '
          'ON review_sessions(status, expires_at)',
        );
        await customStatement('PRAGMA foreign_keys = ON');
      }
      // v7（v3.8）：cards.starred —— 收藏标记。
      //
      // 纯加列，不对既有行做任何计算：旧库打开后每张卡都是 0（未收藏），
      // 旧的备份包也照常恢复（restore 对缺失列取 0）。
      if (from < 7) {
        await m.addColumn(cards, cards.starred);
      }
      // v8（v3.15）：复习会话记住本轮的卡片队列，供「同一天内」中断恢复。
      //
      // 纯加列，旧会话行的队列为 NULL —— 那些会话本来也恢复不了（队列
      // 已经丢了），行为与升级前一致。
      if (from < 8) {
        await m.addColumn(reviewSessions, reviewSessions.cardIdsJson);
        await m.addColumn(reviewSessions, reviewSessions.mixQueueJson);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
      // backfillNoteUids 不在这里跑：它是一次可能扫全表的 SELECT + 逐行 UPDATE，
      // 放在 beforeOpen 就等于阻塞「打开库 → runApp」这段串行时间。
      // 改到首帧之后（main 里 runPostFirstFrameTasks），用户完全感知不到。
    },
  );
}

/// 给缺 uid 的笔记补上稳定标识（schema v3）。幂等：没有待补行时不做任何写入。
///
/// 打开数据库时跑一次，导出/同步前也会再跑一次，保证包里的笔记都能按 uid 对上。
/// 因为要在 SQL 与 Dart 之间来回，不能塞进 onUpgrade 的纯 SQL 迁移里。
Future<int> backfillNoteUids(AppDatabase db) async {
  final pending = await db
      .customSelect('SELECT id FROM notes WHERE uid IS NULL')
      .get();
  if (pending.isEmpty) return 0;
  const uuid = Uuid();
  for (final row in pending) {
    await db.customStatement('UPDATE notes SET uid = ? WHERE id = ?', [
      uuid.v4(),
      row.read<int>('id'),
    ]);
  }
  return pending.length;
}

/// 打开持久化数据库（后台 isolate 执行查询，符合 §7 的 DriftIsolate 口径）。
QueryExecutor openPaperDatabase(String name) => LazyDatabase(() async {
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, '$name.sqlite'));
  return NativeDatabase.createInBackground(file);
});
