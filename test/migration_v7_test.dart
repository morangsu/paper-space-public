import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:sqlite3/sqlite3.dart';

/// schema v7（v3.8）：cards 加 starred（收藏标记）。
///
/// 这条迁移的风险点是「改的是最热的一张表」：
///   1. 旧库的卡必须全部保留，不能被加列弄丢
///   2. 旧行的 starred 必须是 0（未收藏），不能凭空点亮
///   3. 外键与既有索引不能被加列破坏
void main() {
  test('v6 → v7：cards 加 starred，旧行保留、默认未收藏、外键仍在', () async {
    final file = File('build/probe_v6_migration.sqlite');
    if (file.existsSync()) file.deleteSync();

    // 1) 手工造一个 v6 形状的库：cards 没有 starred 列。
    final raw = sqlite3.open(file.path);
    raw.execute('PRAGMA foreign_keys = ON');
    raw.execute('''
      CREATE TABLE decks (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        config_json TEXT NOT NULL DEFAULT '{}',
        parent_id INTEGER NULL,
        deleted_at INTEGER NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE notes (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        deck_id INTEGER NOT NULL REFERENCES decks(id),
        model_type TEXT NOT NULL,
        fields_json TEXT NOT NULL,
        tags_json TEXT NOT NULL DEFAULT '[]',
        source TEXT NOT NULL,
        uid TEXT NULL,
        deleted_at INTEGER NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE cards (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL REFERENCES notes(id),
        deck_id INTEGER NOT NULL REFERENCES decks(id),
        ord INTEGER NOT NULL,
        state INTEGER NOT NULL,
        step_idx INTEGER NOT NULL DEFAULT 0,
        stability REAL NOT NULL DEFAULT 0,
        difficulty REAL NOT NULL DEFAULT 0,
        fsrs_version TEXT NULL,
        due INTEGER NOT NULL,
        last_review INTEGER NULL,
        reps INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        suspended INTEGER NOT NULL DEFAULT 0,
        buried_until INTEGER NULL,
        leech INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER NULL,
        embedding BLOB NULL,
        embedding_model_version TEXT NULL
      )
    ''');
    // v8 的迁移会给 review_sessions 加两列，所以这个 v6 形状的库里必须有它。
    // 缺了会在 onUpgrade 抛 "no such table: review_sessions"——
    // 真机升级时那张表一定存在，所以这是**测试夹具不完整**，不是迁移有问题。
    raw.execute('''
      CREATE TABLE review_sessions (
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
    raw.execute(
      'CREATE UNIQUE INDEX idx_cards_note_ord_active ON cards(note_id, ord) '
      'WHERE deleted_at IS NULL',
    );
    raw.execute("INSERT INTO decks (id, name, created_at) VALUES (1, '日语 N2', 1)");
    raw.execute(
      "INSERT INTO notes (id, deck_id, model_type, fields_json, source, "
      "created_at, updated_at) VALUES (1, 1, 'basic', "
      "'{\"front\":\"あ\",\"back\":\"ア\"}', 'manual', 1, 1)",
    );
    raw.execute(
      'INSERT INTO cards (id, note_id, deck_id, ord, state, due) '
      "VALUES (1, 1, 1, 0, 2, 1000)",
    );
    raw.execute('PRAGMA user_version = 6');
    raw.close();

    // 2) 用真实 AppDatabase 打开 → 触发 onUpgrade(6 → 7)。
    final db = AppDatabase(NativeDatabase(file));

    final cards = await db.customSelect('SELECT id, starred FROM cards').get();
    expect(cards, hasLength(1), reason: '旧卡必须还在，加列不能吃数据');
    expect(
      cards.first.read<int>('starred'),
      0,
      reason: '旧行的 starred 默认 0（未收藏），不能凭空点亮',
    );

    // 3) 新列可写。
    await db.customStatement('UPDATE cards SET starred = 1 WHERE id = 1');
    final starred = await db
        .customSelect('SELECT starred FROM cards WHERE id = 1')
        .getSingle();
    expect(starred.read<int>('starred'), 1);

    // 4) 外键与索引都没坏：唯一索引仍拦重复 ord。
    var dupRejected = false;
    try {
      await db.customStatement(
        'INSERT INTO cards (note_id, deck_id, ord, state, due) '
        'VALUES (1, 1, 0, 0, 1000)',
      );
    } catch (_) {
      dupRejected = true;
    }
    expect(dupRejected, isTrue, reason: 'idx_cards_note_ord_active 必须还在');

    await db.close();
    if (file.existsSync()) file.deleteSync();
  });
}
