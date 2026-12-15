import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../cards/models.dart';

/// 会话类型（契约 §3.6）。
enum AiSessionKind {
  oneShot('one_shot', '一次性提问'),
  thread('thread', '持续讨论');

  const AiSessionKind(this.wire, this.label);

  final String wire;
  final String label;

  static AiSessionKind fromWire(String wire) =>
      wire == oneShot.wire ? oneShot : thread;
}

/// AI 消息角色。
enum AiRole {
  user('user'),
  assistant('assistant'),
  system('system');

  const AiRole(this.wire);

  final String wire;

  static AiRole fromWire(String wire) => switch (wire) {
    'user' => user,
    'assistant' => assistant,
    _ => system,
  };
}

/// 记忆作用域（契约 §7.20：两套独立，全局在前）。
enum AiMemoryScope {
  global('global'),
  session('session');

  const AiMemoryScope(this.wire);

  final String wire;

  static AiMemoryScope fromWire(String wire) =>
      wire == session.wire ? session : global;
}

class AiSession {
  const AiSession({
    required this.id,
    required this.title,
    required this.kind,
    required this.prompt,
    required this.model,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final AiSessionKind kind;
  final String prompt;
  final String model;
  final DateTime createdAt;
  final DateTime updatedAt;

  AiSession copyWith({
    String? title,
    AiSessionKind? kind,
    String? prompt,
    String? model,
  }) => AiSession(
    id: id,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    prompt: prompt ?? this.prompt,
    model: model ?? this.model,
    createdAt: createdAt,
    updatedAt: DateTime.now().toUtc(),
  );
}

class AiMessage {
  const AiMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.citedCardIds,
    required this.trimmed,
    required this.createdAt,
  });

  final int id;
  final int sessionId;
  final AiRole role;
  final String content;
  final List<int> citedCardIds;

  /// 被上下文预算裁剪掉的较早消息（本地仍保留全文，ADR-001 §3）。
  final bool trimmed;
  final DateTime createdAt;
}

class AiMemory {
  const AiMemory({
    required this.id,
    required this.scope,
    required this.sessionId,
    required this.title,
    required this.content,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final AiMemoryScope scope;

  /// scope = session 时才有值。
  final int? sessionId;
  final String title;
  final String content;
  final bool enabled;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class AiDraft {
  const AiDraft({
    required this.id,
    required this.front,
    required this.back,
    required this.tags,
    required this.sessionId,
    required this.messageId,
    required this.deckId,
    required this.importedCardId,
    required this.createdAt,
    this.modelType = NoteModelType.basic,
    this.fields = const {},
  });

  final int id;

  /// 列表摘要（basic 时等于 fields 的 front）。
  final String front;
  final String back;
  final List<String> tags;
  final int? sessionId;
  final int? messageId;
  final int? deckId;

  /// schema v5：卡片类型与结构化内容（与 notes.fields_json 同构）。
  final NoteModelType modelType;
  final Map<String, dynamic> fields;

  /// 填空卡原始文本（含 {{cN::...}}）；其他卡型为空串。
  String get clozeText => (fields['text'] as String?) ?? '';

  /// 选择题题干 / 选项 / 正确项下标。
  String get choiceQuestion => (fields['question'] as String?) ?? '';
  List<String> get choiceOptions =>
      ((fields['options'] as List?) ?? const []).cast<String>();
  int get choiceAnswer => (fields['answer'] as num?)?.toInt() ?? 0;

  /// 已入库的卡片 id（非空表示已入库，不再出现在待审列表）。
  final int? importedCardId;
  final DateTime createdAt;

  bool get isPending => importedCardId == null;
}

abstract interface class AiRepository {
  Future<List<AiSession>> listSessions({int limit = 20});
  Future<AiSession?> findSession(int id);
  Future<AiSession> createSession({
    String? title,
    AiSessionKind kind = AiSessionKind.thread,
    String prompt = '',
  });
  Future<void> updateSession(AiSession session);
  Future<void> deleteSession(int id);

  Future<List<AiMessage>> listMessages(int sessionId);
  Future<AiMessage> appendMessage({
    required int sessionId,
    required AiRole role,
    required String content,
    List<int> citedCardIds = const [],
  });
  Future<void> markTrimmed(List<int> messageIds);
  Future<void> deleteMessagesFrom(int sessionId, {required int messageId});

  /// 删除**单条**消息（物理删除，不回显）。
  ///
  /// v3.0 契约 §2.2：消息是硬删、会话是软删，两者刻意不一致。
  /// 「撤销」由调用方在 5 秒内取消这次调用实现——没删过就没有恢复逻辑。
  Future<void> deleteMessage(int messageId);

  /// 彻底清除：物理删除所有会话、其消息、以及挂在这些会话上的记忆。
  ///
  /// 契约 §2.4 + 决策：global 记忆与草稿**保留**（草稿有自己的删除）
  /// 返回 (删除的会话数, 删除的消息数)。
  Future<(int, int)> purgeAllSessions();

  Future<List<AiMemory>> listMemories({int? sessionId});
  Future<AiMemory> addMemory({
    required AiMemoryScope scope,
    int? sessionId,
    required String title,
    required String content,
  });
  Future<void> updateMemory(AiMemory memory);
  Future<void> deleteMemory(int id);

  Future<List<AiDraft>> listDrafts({bool onlyPending = true});
  Future<AiDraft> addDraft({
    required String front,
    required String back,
    List<String> tags = const [],
    int? sessionId,
    int? messageId,
    int? deckId,
    NoteModelType modelType = NoteModelType.basic,
    Map<String, dynamic> fields = const {},
  });
  Future<void> markDraftImported(int id, int cardId);

  /// 编辑草稿内容（契约 §3.7：草稿列表要能编辑）。
  Future<void> updateDraft({
    required int id,
    required String front,
    required String back,
    List<String> tags = const [],
    NoteModelType modelType = NoteModelType.basic,
    Map<String, dynamic> fields = const {},
  });
  Future<void> deleteDraft(int id);
}

class DriftAiRepository implements AiRepository {
  DriftAiRepository(this._db);

  final AppDatabase _db;

  static int _ms(DateTime at) => at.toUtc().millisecondsSinceEpoch;

  @override
  Future<List<AiSession>> listSessions({int limit = 20}) async {
    final rows =
        await (_db.select(_db.aiSessions)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
              ..limit(limit))
            .get();
    return rows.map(_toSession).toList();
  }

  @override
  Future<AiSession?> findSession(int id) async {
    final row = await (_db.select(
      _db.aiSessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toSession(row);
  }

  @override
  Future<AiSession> createSession({
    String? title,
    AiSessionKind kind = AiSessionKind.thread,
    String prompt = '',
  }) async {
    final now = DateTime.now().toUtc();
    final id = await _db
        .into(_db.aiSessions)
        .insert(
          AiSessionsCompanion.insert(
            title: Value(title ?? '新会话'),
            kind: Value(kind.wire),
            prompt: Value(prompt),
            createdAt: _ms(now),
            updatedAt: _ms(now),
          ),
        );
    return (await findSession(id))!;
  }

  @override
  Future<void> updateSession(AiSession session) async {
    await (_db.update(
      _db.aiSessions,
    )..where((t) => t.id.equals(session.id))).write(
      AiSessionsCompanion(
        title: Value(session.title),
        kind: Value(session.kind.wire),
        prompt: Value(session.prompt),
        model: Value(session.model),
        updatedAt: Value(_ms(DateTime.now())),
      ),
    );
  }

  @override
  Future<void> deleteSession(int id) async {
    // 软删会话；消息与记忆跟着不再被读取（保留原文，符合「本地永不动数据」）。
    await (_db.update(_db.aiSessions)..where((t) => t.id.equals(id))).write(
      AiSessionsCompanion(deletedAt: Value(_ms(DateTime.now()))),
    );
  }

  @override
  Future<List<AiMessage>> listMessages(int sessionId) async {
    final rows =
        await (_db.select(_db.aiMessages)
              ..where((t) => t.sessionId.equals(sessionId))
              ..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return rows.map(_toMessage).toList();
  }

  @override
  Future<AiMessage> appendMessage({
    required int sessionId,
    required AiRole role,
    required String content,
    List<int> citedCardIds = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = await _db
        .into(_db.aiMessages)
        .insert(
          AiMessagesCompanion.insert(
            sessionId: sessionId,
            role: role.wire,
            content: content,
            citedCardIds: Value(jsonEncode(citedCardIds)),
            createdAt: _ms(now),
          ),
        );
    // 顺带把会话顶到最近使用。
    await (_db.update(_db.aiSessions)..where((t) => t.id.equals(sessionId)))
        .write(AiSessionsCompanion(updatedAt: Value(_ms(now))));
    final row = await (_db.select(
      _db.aiMessages,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toMessage(row);
  }

  @override
  Future<void> markTrimmed(List<int> messageIds) async {
    if (messageIds.isEmpty) return;
    await (_db.update(_db.aiMessages)..where((t) => t.id.isIn(messageIds)))
        .write(const AiMessagesCompanion(trimmed: Value(1)));
  }

  @override
  Future<void> deleteMessagesFrom(
    int sessionId, {
    required int messageId,
  }) async {
    await (_db.delete(_db.aiMessages)..where(
          (t) =>
              t.sessionId.equals(sessionId) &
              t.id.isBiggerOrEqualValue(messageId),
        ))
        .go();
  }

  @override
  Future<void> deleteMessage(int messageId) async {
    await (_db.delete(_db.aiMessages)..where((t) => t.id.equals(messageId)))
        .go();
  }

  @override
  Future<(int, int)> purgeAllSessions() async {
    return _db.transaction(() async {
      final sessionRows = await _db
          .customSelect('SELECT id FROM ai_sessions')
          .get();
      final sessionIds = [
        for (final row in sessionRows) row.read<int>('id'),
      ];
      final msgCount = await _db
          .customSelect('SELECT COUNT(*) AS c FROM ai_messages')
          .getSingle();

      // 顺序：先删子表再删父表，避免外键悬空。
      await _db.customStatement('DELETE FROM ai_messages');
      // 会话记忆（scope='session'）跟着走；global 记忆与草稿保留。
      await _db.customStatement(
        "DELETE FROM ai_memories WHERE scope = 'session'",
      );
      await _db.customStatement('DELETE FROM ai_sessions');
      // 顺手清掉已软删但还留着的行（旧版本遗留）。
      await _db.customStatement('DELETE FROM ai_sessions WHERE deleted_at IS NOT NULL');

      return (sessionIds.length, msgCount.read<int>('c'));
    });
  }

  @override
  Future<List<AiMemory>> listMemories({int? sessionId}) async {
    // 全局在前、会话在后（契约 §7.20）。
    final rows =
        await (_db.select(_db.aiMemories)
              ..where(
                (t) => sessionId == null
                    ? t.scope.equals(AiMemoryScope.global.wire)
                    : (t.scope.equals(AiMemoryScope.global.wire) |
                          (t.scope.equals(AiMemoryScope.session.wire) &
                              t.sessionId.equals(sessionId))),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.scope), // global < session（字母序）
                (t) => OrderingTerm.asc(t.createdAt),
              ]))
            .get();
    return rows.map(_toMemory).toList();
  }

  @override
  Future<AiMemory> addMemory({
    required AiMemoryScope scope,
    int? sessionId,
    required String title,
    required String content,
  }) async {
    final now = DateTime.now().toUtc();
    final id = await _db
        .into(_db.aiMemories)
        .insert(
          AiMemoriesCompanion.insert(
            scope: scope.wire,
            sessionId: Value(sessionId),
            title: title,
            content: content,
            createdAt: _ms(now),
            updatedAt: _ms(now),
          ),
        );
    final row = await (_db.select(
      _db.aiMemories,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toMemory(row);
  }

  @override
  Future<void> updateMemory(AiMemory memory) async {
    await (_db.update(
      _db.aiMemories,
    )..where((t) => t.id.equals(memory.id))).write(
      AiMemoriesCompanion(
        title: Value(memory.title),
        content: Value(memory.content),
        enabled: Value(memory.enabled ? 1 : 0),
        updatedAt: Value(_ms(DateTime.now())),
      ),
    );
  }

  @override
  Future<void> deleteMemory(int id) async {
    await (_db.delete(_db.aiMemories)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<List<AiDraft>> listDrafts({bool onlyPending = true}) async {
    final rows =
        await (_db.select(_db.aiDrafts)
              ..where(
                (t) => onlyPending
                    ? t.importedCardId.isNull()
                    : const Constant(true),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
            .get();
    return rows.map(_toDraft).toList();
  }

  @override
  Future<AiDraft> addDraft({
    required String front,
    required String back,
    List<String> tags = const [],
    int? sessionId,
    int? messageId,
    int? deckId,
    NoteModelType modelType = NoteModelType.basic,
    Map<String, dynamic> fields = const {},
  }) async {
    // 未显式给 fields 时按 basic 语义兜底，保证老调用点行为不变。
    final payload = fields.isEmpty
        ? <String, dynamic>{'front': front, 'back': back}
        : fields;
    final id = await _db
        .into(_db.aiDrafts)
        .insert(
          AiDraftsCompanion.insert(
            front: front,
            back: back,
            tagsJson: Value(jsonEncode(tags)),
            sessionId: Value(sessionId),
            messageId: Value(messageId),
            deckId: Value(deckId),
            modelType: Value(modelType.wire),
            fieldsJson: Value(jsonEncode(payload)),
            createdAt: _ms(DateTime.now()),
          ),
        );
    final row = await (_db.select(
      _db.aiDrafts,
    )..where((t) => t.id.equals(id))).getSingle();
    return _toDraft(row);
  }

  @override
  Future<void> updateDraft({
    required int id,
    required String front,
    required String back,
    List<String> tags = const [],
    NoteModelType modelType = NoteModelType.basic,
    Map<String, dynamic> fields = const {},
  }) async {
    final payload = fields.isEmpty
        ? <String, dynamic>{'front': front, 'back': back}
        : fields;
    await (_db.update(_db.aiDrafts)..where((t) => t.id.equals(id))).write(
      AiDraftsCompanion(
        front: Value(front),
        back: Value(back),
        tagsJson: Value(jsonEncode(tags)),
        modelType: Value(modelType.wire),
        fieldsJson: Value(jsonEncode(payload)),
      ),
    );
  }

  @override
  Future<void> markDraftImported(int id, int cardId) async {
    await (_db.update(_db.aiDrafts)..where((t) => t.id.equals(id))).write(
      AiDraftsCompanion(importedCardId: Value(cardId)),
    );
  }

  @override
  Future<void> deleteDraft(int id) async {
    await (_db.delete(_db.aiDrafts)..where((t) => t.id.equals(id))).go();
  }

  AiSession _toSession(AiSessionRow r) => AiSession(
    id: r.id,
    title: r.title,
    kind: AiSessionKind.fromWire(r.kind),
    prompt: r.prompt,
    model: r.model,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      r.createdAt,
      isUtc: true,
    ).toLocal(),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      r.updatedAt,
      isUtc: true,
    ).toLocal(),
  );

  AiMessage _toMessage(AiMessageRow r) => AiMessage(
    id: r.id,
    sessionId: r.sessionId,
    role: AiRole.fromWire(r.role),
    content: r.content,
    citedCardIds: (jsonDecode(r.citedCardIds) as List).cast<int>(),
    trimmed: r.trimmed != 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      r.createdAt,
      isUtc: true,
    ).toLocal(),
  );

  AiMemory _toMemory(AiMemoryRow r) => AiMemory(
    id: r.id,
    scope: AiMemoryScope.fromWire(r.scope),
    sessionId: r.sessionId,
    title: r.title,
    content: r.content,
    enabled: r.enabled != 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      r.createdAt,
      isUtc: true,
    ).toLocal(),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      r.updatedAt,
      isUtc: true,
    ).toLocal(),
  );

  AiDraft _toDraft(AiDraftRow r) {
    // schema v5 之前的老行 fields_json 是 '{}'：按 basic 语义用 front/back 兜底。
    Map<String, dynamic> fields;
    try {
      final raw = jsonDecode(r.fieldsJson);
      fields = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    } on FormatException {
      fields = <String, dynamic>{};
    }
    if (fields.isEmpty) {
      fields = <String, dynamic>{'front': r.front, 'back': r.back};
    }
    return AiDraft(
      id: r.id,
      front: r.front,
      back: r.back,
      tags: (jsonDecode(r.tagsJson) as List).cast<String>(),
      sessionId: r.sessionId,
      messageId: r.messageId,
      deckId: r.deckId,
      importedCardId: r.importedCardId,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        r.createdAt,
        isUtc: true,
      ).toLocal(),
      modelType: NoteModelType.fromWire(r.modelType),
      fields: fields,
    );
  }
}
