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
  // v3.8（schema v7）：收藏标记。
  //
  // 纯标记，不参与调度：收藏的卡照常到期、照常出队，只是飘带变实心、
  // 卡库可以按它筛。用 0/1 而不是 BoolColumn，与 leech/suspended 一致。
  IntColumn get starred => integer().withDefault(const Constant(0))();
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

  /// 单科会话 = 该科 id；**混合会话 = NULL**（v3.0.1，schema v6）。
  ///
  /// 契约原本写「约定 deck_id = 0 表示混合」，但这一列是外键，而打开库时
  /// 有 PRAGMA foreign_keys = ON，插 0 直接 FOREIGN KEY constraint failed。
  /// 所以改成可空：NULL 才是「不属于任何单科」的正确表达。
  IntColumn get deckId => integer().nullable().references(Decks, #id)();

  /// 混合会话按科目拆分的预留：「{"3":{"r":5,"n":1}}」（JSON）。
  ///
  /// 单科会话为 NULL，沿用列上的 reserved_review / reserved_new 即可。
  /// 混合会话结束时必须**按科目**归还预留，而这两列只存得下总数，
  /// 不记拆分就会出现「结束混合复习后某科额度凭空少了」。
  TextColumn get reservedByDeck => text().nullable()();
  TextColumn get dateLocal => text()();
  IntColumn get startedAt => integer()();
  IntColumn get expiresAt => integer()();
  IntColumn get status => integer()();
  IntColumn get reservedReview => integer()();
  IntColumn get reservedNew => integer()();
  IntColumn get finishedAt => integer().nullable()();

  /// 这一轮的完整卡片队列（JSON 数组，v3.15 / schema v8）。
  ///
  /// 会话原本只存额度预留，**不存「这一批有哪几张」**——队列只活在内存里。
  /// 进程被杀 / 切后台被回收 / 重启后队列就没了：已评过的卡记在
  /// review_logs 里，但「还剩哪几张没做」无从得知，用户只能重新开一批。
  ///
  /// 恢复只在**同一天内**发生：隔天回来应该直接进新一天的复习。
  /// 昨天的队列今天可能已经不 due（用户可能在别的设备复习过），
  /// 硬恢复等于给出一个过期队列；而且昨天的剩余额度对今天没有意义。
  ///
  /// NULL = 旧会话，或混合会话（混合的队列另存 mixQueueJson）。
  TextColumn get cardIdsJson => text().nullable()();

  /// 混合会话的队列 + 每张卡的科目 id。
  ///
  /// 混合复习跨科目，恢复时既要卡片顺序，也要每张卡属于哪一科
  /// （画科目胶囊、按科目结算都靠它），所以单独一列存
  /// {"cardIds":[],"deckIds":[]}。
  TextColumn get mixQueueJson => text().nullable()();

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

// ─────────────────────────────────────────────────────────────────────────
// schema v4：AI（阶段④）。五张表，全部是本机数据；云端密钥**不进这张库**，
// 单独走 AiSecretStore（AES-GCM + Keystore 派生的本机密钥），备份也排除它。
// ─────────────────────────────────────────────────────────────────────────

@DataClassName('AiSessionRow')
class AiSessions extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 会话标题（用户可改，默认取首条消息前 20 字）。
  TextColumn get title => text().withDefault(const Constant('新会话'))();

  /// one_shot（一次性提问） / thread（持续讨论）。见契约 §3.6。
  TextColumn get kind => text().withDefault(const Constant('thread'))();

  /// 本会话专属提示词（会话设置抽屉里可改）。
  TextColumn get prompt => text().withDefault(const Constant(''))();

  /// 本会话用的模型名（空 = 跟随全局默认）。
  TextColumn get model => text().withDefault(const Constant(''))();

  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  /// 软删：清理会话时不物理删除，便于「撤销」。
  IntColumn get deletedAt => integer().nullable()();
}

@DataClassName('AiMessageRow')
class AiMessages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId => integer().references(AiSessions, #id)();

  /// user / assistant / system。
  TextColumn get role => text()();
  TextColumn get content => text()();

  /// 被引用的卡片 id（JSON 数组，可空）；发送时作为召回证据带进上下文。
  TextColumn get citedCardIds => text().withDefault(const Constant('[]'))();

  /// 这条消息是否被上下文裁剪掉（本地永远保留全文，ADR-001 §3）。
  IntColumn get trimmed => integer().withDefault(const Constant(0))();

  IntColumn get createdAt => integer()();
}

@DataClassName('AiMemoryRow')
class AiMemories extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 'global' 或 'session'。两套独立，发送时全局在前（契约 §7.20）。
  TextColumn get scope => text()();

  /// scope='session' 时指向的会话；global 时为 NULL。
  IntColumn get sessionId => integer().nullable()();

  TextColumn get title => text()();
  TextColumn get content => text()();
  IntColumn get enabled => integer().withDefault(const Constant(1))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

@DataClassName('AiDraftRow')
class AiDrafts extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 展示用摘要：列表里没必要为每张草稿解析 fields_json。
  /// 真正的内容以 [fieldsJson] 为准（basic 时两者一致）。
  TextColumn get front => text()();
  TextColumn get back => text()();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();

  /// schema v5：卡型。basic / cloze / choice，与 notes.model_type 同一套取值，
  /// 这样草稿入库时能直接按卡型走 createClozeNote / createChoiceNote。
  TextColumn get modelType => text().withDefault(const Constant('basic'))();

  /// schema v5：与 notes.fields_json 同构的内容（basic: front/back，
  /// cloze: text，choice: question/options/answer）。
  TextColumn get fieldsJson => text().withDefault(const Constant('{}'))();

  /// 来源会话与消息（可空：手工粘贴也允许进草稿）。
  IntColumn get sessionId => integer().nullable()();
  IntColumn get messageId => integer().nullable()();

  /// 目标科目；入库时用它建卡。
  IntColumn get deckId => integer().nullable()();

  /// 入库后写回新卡 id，避免重复入库。
  IntColumn get importedCardId => integer().nullable()();

  IntColumn get createdAt => integer()();
}
