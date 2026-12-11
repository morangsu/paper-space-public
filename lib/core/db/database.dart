import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [Decks, Notes, Cards, ReviewLogs, DailyCounters, ReviewSessions, AppSettings],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      // §5.1：唯一性只约束活跃卡，允许已软删卡占用同一 (note_id, ord)。
      await customStatement(
        'CREATE UNIQUE INDEX idx_cards_note_ord_active ON cards(note_id, ord) '
        'WHERE deleted_at IS NULL',
      );
      await customStatement('CREATE INDEX idx_cards_deck_due ON cards(deck_id, due)');
      await customStatement('CREATE INDEX idx_cards_due ON cards(due)');
      await customStatement('CREATE INDEX idx_notes_deck ON notes(deck_id)');
      await customStatement('CREATE INDEX idx_logs_card ON review_logs(card_id)');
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
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}

/// 打开持久化数据库（后台 isolate 执行查询，符合 §7 的 DriftIsolate 口径）。
QueryExecutor openPaperDatabase(String name) => LazyDatabase(() async {
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, '$name.sqlite'));
  return NativeDatabase.createInBackground(file);
});
