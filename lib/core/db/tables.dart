import 'package:drift/drift.dart';

/// §5.1 表结构。V1 约定：一个 Deck 即一个科目（§5.9），单层、parent_id 留空。

@DataClassName('DeckRow')
class Decks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get configJson => text().withDefault(const Constant('{}'))();
  IntColumn get parentId => integer().nullable()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get createdAt => integer()();
}

@DataClassName('NoteRow')
class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get deckId => integer().references(Decks, #id)();
  TextColumn get modelType => text()();
  TextColumn get fieldsJson => text()();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get source => text()();
  /// schema v3：跨设备稳定标识（UUID v4）。双向同步按它认「同一篇笔记」，
  /// 旧行在打开数据库时由 backfillNoteUids 补写。
  TextColumn get uid => text().nullable()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

@DataClassName('CardRow')
class Cards extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get noteId => integer().references(Notes, #id)();
  IntColumn get deckId => integer().references(Decks, #id)();
  IntColumn get ord => integer()();
  IntColumn get state => integer()();
  IntColumn get stepIdx => integer().withDefault(const Constant(0))();
  RealColumn get stability => real().withDefault(const Constant(0))();
  RealColumn get difficulty => real().withDefault(const Constant(0))();
  TextColumn get fsrsVersion => text().nullable()();
  IntColumn get due => integer()();
  IntColumn get lastReview => integer().nullable()();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  IntColumn get suspended => integer().withDefault(const Constant(0))();
  // V1.1（附录 G）：埋藏到本地次日 0 点；leech 为永久标记（1 = 已触发阈值）。
  IntColumn get buriedUntil => integer().nullable()();
  IntColumn get leech => integer().withDefault(const Constant(0))();
  IntColumn get deletedAt => integer().nullable()();
  BlobColumn get embedding => blob().nullable()();
  TextColumn get embeddingModelVersion => text().nullable()();
}

@DataClassName('ReviewLogRow')
class ReviewLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get cardId => integer().nullable()();
  IntColumn get grade => integer()();
  IntColumn get reviewedAt => integer()();
  TextColumn get reviewedLocalDate => text()();
  TextColumn get fsrsVersion => text()();
  IntColumn get stateBefore => integer()();
  IntColumn get stateAfter => integer()();
  IntColumn get elapsedMs => integer()();
  RealColumn get elapsedDays => real()();
  RealColumn get scheduledDays => real().nullable()();
  IntColumn get intervalBeforeMs => integer().nullable()();
  RealColumn get stabilityAfter => real()();
  RealColumn get difficultyAfter => real()();
}

@DataClassName('DailyCounterRow')
class DailyCounters extends Table {
  TextColumn get dateLocal => text()();
  IntColumn get deckId => integer().references(Decks, #id)();
  IntColumn get newCount => integer().withDefault(const Constant(0))();
  IntColumn get reviewCount => integer().withDefault(const Constant(0))();
  IntColumn get reservedReview => integer().withDefault(const Constant(0))();
  IntColumn get reservedNew => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {dateLocal, deckId};
}

@DataClassName('ReviewSessionRow')
class ReviewSessions extends Table {
  TextColumn get id => text()();
  IntColumn get deckId => integer().references(Decks, #id)();
  TextColumn get dateLocal => text()();
  IntColumn get startedAt => integer()();
  IntColumn get expiresAt => integer()();
  IntColumn get status => integer()();
  IntColumn get reservedReview => integer()();
  IntColumn get reservedNew => integer()();
  IntColumn get finishedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AppSettingRow')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
