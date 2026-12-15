import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ai_repository.dart';

void main() {
  late AppDatabase db;
  late DriftAiRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftAiRepository(db);
  });
  tearDown(() => db.close());

  Future<AiSession> newSession(String title) =>
      repo.createSession(title: title);

  test('deleteMessage 只删指定那条，物理删除', () async {
    final s = await newSession('测试');
    final a = await repo.appendMessage(
      sessionId: s.id,
      role: AiRole.user,
      content: '第一条',
    );
    await repo.appendMessage(
      sessionId: s.id,
      role: AiRole.assistant,
      content: '第二条',
    );

    await repo.deleteMessage(a.id);

    final left = await repo.listMessages(s.id);
    expect(left, hasLength(1));
    expect(left.first.content, '第二条');
    // 物理删除：库里查不到这条 id
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM ai_messages WHERE id = ?',
            variables: [Variable.withInt(a.id)])
        .getSingle();
    expect(row.read<int>('c'), 0);
  });

  test('彻底清除：会话与消息清空，global 记忆保留，session 记忆删除', () async {
    final s1 = await newSession('会话一');
    final s2 = await newSession('会话二');
    await repo.appendMessage(
      sessionId: s1.id,
      role: AiRole.user,
      content: 'a',
    );
    await repo.appendMessage(
      sessionId: s2.id,
      role: AiRole.user,
      content: 'b',
    );
    await repo.addMemory(
      scope: AiMemoryScope.global,
      title: '全局',
      content: '保留我',
    );
    await repo.addMemory(
      scope: AiMemoryScope.session,
      sessionId: s1.id,
      title: '会话记忆',
      content: '跟着会话走',
    );

    final (sessions, messages) = await repo.purgeAllSessions();

    expect(sessions, 2);
    expect(messages, 2);
    expect(await repo.listSessions(limit: 100), isEmpty);

    final mems = await repo.listMemories();
    expect(mems, hasLength(1));
    expect(mems.first.title, '全局');

    for (final t in ['ai_messages', 'ai_sessions']) {
      final row = await db
          .customSelect('SELECT COUNT(*) AS c FROM $t')
          .getSingle();
      expect(row.read<int>('c'), 0, reason: '$t 应被清空');
    }
  });

  test('彻底清除不动草稿', () async {
    final s = await newSession('会话');
    await repo.addDraft(front: '问', back: '答');
    await repo.purgeAllSessions();
    // 草稿有自己的删除入口，彻底清除不该动它
    final drafts = await repo.listDrafts();
    expect(drafts, isNotEmpty);
    expect(s.id, greaterThan(0));
  });

  test('清空后 count 为 0 时返回 (0,0)', () async {
    final (sessions, messages) = await repo.purgeAllSessions();
    expect(sessions, 0);
    expect(messages, 0);
  });
}
