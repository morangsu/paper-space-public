import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:sqlite3/sqlite3.dart';

/// 迁移是唯一「改了别人已经存好的数据」的地方，必须有实测，
/// 不能只靠 onUpgrade 的代码看起来对。
void main() {
  test('v5 → v6：review_sessions 重建，旧行保留、deck_id 变可空、外键不丢', () async {
    final file = File('build/probe_v5_migration.sqlite');
    if (file.existsSync()) file.deleteSync();

    // 1) 手工造一个 v5 形状的库（deck_id NOT NULL + 外键）。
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
      CREATE TABLE review_sessions (
        id TEXT NOT NULL PRIMARY KEY,
        deck_id INTEGER NOT NULL REFERENCES decks(id),
        date_local TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        status INTEGER NOT NULL,
        reserved_review INTEGER NOT NULL,
        reserved_new INTEGER NOT NULL,
        finished_at INTEGER NULL
      )
    ''');
    // v3.8 起本机会一路迁到 v7，v7 会对 cards 加 starred 列。
    // 这条测试只关心 review_sessions，但库必须有一个 cards 表，
    // 否则 addColumn 找不到表直接抛。列按 v5 形状给（无 starred）。
    raw.execute('''
      CREATE TABLE cards (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL,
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
    raw.execute(
      "INSERT INTO decks (id, name, created_at) VALUES (7, '日语 N2', 1000)",
    );
    raw.execute(
      "INSERT INTO review_sessions "
      '(id, deck_id, date_local, started_at, expires_at, status, '
      ' reserved_review, reserved_new) '
      "VALUES ('s-old', 7, '2026-12-13', 10, 20, 1, 5, 2)",
    );
    raw.execute('PRAGMA user_version = 5');
    raw.close();

    // 2) 用真实 AppDatabase 打开 → 触发 onUpgrade(5 → 6)。
    final db = AppDatabase(NativeDatabase(file));

    final rows = await db
        .customSelect(
          'SELECT id, deck_id, reserved_by_deck, reserved_review, reserved_new '
          'FROM review_sessions',
        )
        .get();
    expect(rows, hasLength(1), reason: '旧会话行必须还在，不能被重建吃掉');
    expect(rows.first.read<String>('id'), 's-old');
    expect(rows.first.read<int?>('deck_id'), 7, reason: '单科会话的 deck_id 保留');
    expect(
      rows.first.read<String?>('reserved_by_deck'),
      isNull,
      reason: '新列对旧行是 NULL',
    );
    expect(rows.first.read<int>('reserved_review'), 5);
    expect(rows.first.read<int>('reserved_new'), 2);

    // 3) 迁移后能插 NULL（混合会话）。
    await db.customStatement(
      "INSERT INTO review_sessions "
      '(id, deck_id, date_local, started_at, expires_at, status, '
      ' reserved_review, reserved_new) '
      "VALUES ('m-1', NULL, '2026-12-14', 1, 2, 0, 3, 0)",
    );
    final mixed = await db
        .customSelect("SELECT deck_id FROM review_sessions WHERE id = 'm-1'")
        .getSingle();
    expect(mixed.read<int?>('deck_id'), isNull);

    // 4) 外键不能被迁移弄丢：指向不存在的科目仍要失败。
    var enforced = false;
    try {
      await db.customStatement(
        "INSERT INTO review_sessions "
        '(id, deck_id, date_local, started_at, expires_at, status, '
        ' reserved_review, reserved_new) '
        "VALUES ('bad', 999, '2026-12-14', 1, 2, 0, 1, 0)",
      );
    } catch (_) {
      enforced = true;
    }
    expect(enforced, isTrue, reason: '重建表时 PRAGMA foreign_keys 关了，必须再打开');

    await db.close();
    if (file.existsSync()) file.deleteSync();
  });
}
