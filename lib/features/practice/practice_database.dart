import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'practice_database.g.dart';

/// 刷题模块的独立 SQLite 数据库（`practice.sqlite`）。
///
/// 刻意不建在 `paper_space.sqlite` 里：刷题不参与 FSRS，也不改主库 schema；
/// 需要跨设备同步时，单独按行导出/合并即可。
///
/// 每张业务表都留 `updated_at` 与 `deleted_at`：
/// - `updated_at` 给同步做逐行最后写入者胜（LWW）判定；
/// - `deleted_at` 是墓碑，删除操作也能同步，不会被对端旧数据复活。
@DataClassName('PracticeBankRow')
class PracticeBankRows extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get source => text().withDefault(const Constant(''))();
  IntColumn get ord => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PracticeQuestionRow')
class PracticeQuestionRows extends Table {
  TextColumn get bankId => text()();
  TextColumn get id => text()();
  IntColumn get ord => integer().withDefault(const Constant(0))();

  /// `PracticeQuestion.toJson()` 的结果。题干/选项/答案/图片都在里面。
  TextColumn get payloadJson => text()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {bankId, id};
}

@DataClassName('PracticeStatRow')
class PracticeStatRows extends Table {
  TextColumn get bankId => text()();
  TextColumn get questionId => text()();

  /// `PracticeQuestionStats.toJson()` 的结果。
  TextColumn get payloadJson => text()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {bankId, questionId};
}

@DataClassName('PracticeMetaRow')
class PracticeMetaRows extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    PracticeBankRows,
    PracticeQuestionRows,
    PracticeStatRows,
    PracticeMetaRows,
  ],
)
class PracticeDatabase extends _$PracticeDatabase {
  PracticeDatabase(super.e);

  PracticeDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE INDEX idx_practice_questions_bank_ord '
        'ON practice_question_rows(bank_id, ord)',
      );
      await customStatement(
        'CREATE INDEX idx_practice_stats_updated '
        'ON practice_stat_rows(updated_at)',
      );
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// 打开独立的刷题数据库。默认位于应用支持目录，与 `paper_space.sqlite` 同目录。
QueryExecutor openPracticeDatabase() => LazyDatabase(() async {
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, 'practice.sqlite'));
  return NativeDatabase.createInBackground(file);
});
