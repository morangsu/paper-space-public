import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_sqlite_store.dart';
import 'package:paper_space/features/practice/practice_store.dart';

PracticeData _sample() => PracticeData(
  banks: const [
    PracticeBank(
      id: 'b1',
      title: 'SQLite 测试',
      source: '源文件.pdf',
      createdAt: 1000,
      questions: [
        PracticeQuestion(
          id: 'q1',
          chapter: '第一章',
          type: PracticeQuestionType.single,
          stem: '1+1=?',
          options: ['1', '2'],
          correctOptions: [1],
        ),
        PracticeQuestion(
          id: 'q2',
          chapter: '第二章',
          type: PracticeQuestionType.fill,
          stem: '2+2=?',
          blanks: [
            ['4'],
          ],
        ),
      ],
    ),
  ],
  stats: {
    statsKey('b1', 'q1'): const PracticeQuestionStats(
      attempts: 2,
      correct: 1,
      wrong: 1,
      lastAnswer: 'A',
    ),
  },
  aiReasoningEffort: 'high',
  activeSession: const PracticeActiveSession(
    bankId: 'b1',
    questionIds: ['q1', 'q2'],
    index: 1,
    answeredIds: ['q1'],
    optionSeed: 42,
  ),
);

void main() {
  test('往返读写保留题目顺序、统计、断点与设置', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final store = DriftPracticeStore(db, legacyStore: MemoryPracticeStore());
    await store.save(_sample());
    final loaded = await store.load();
    expect(loaded.banks, hasLength(1));
    expect(loaded.banks.single.title, 'SQLite 测试');
    expect(loaded.banks.single.source, '源文件.pdf');
    expect(loaded.banks.single.questions.map((q) => q.id), ['q1', 'q2']);
    expect(loaded.banks.single.questions[0].options, ['1', '2']);
    expect(loaded.banks.single.questions[1].blanks, [
      ['4'],
    ]);
    final stat = loaded.statsFor('b1', 'q1');
    expect(stat.attempts, 2);
    expect(stat.lastAnswer, 'A');
    expect(loaded.aiReasoningEffort, 'high');
    expect(loaded.activeSession?.questionIds, ['q1', 'q2']);
    expect(loaded.activeSession?.answeredIds, ['q1']);
    expect(loaded.activeSession?.optionSeed, 42);
  });

  test('提交新作答只更新对应统计行并推进 updated_at', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final store = DriftPracticeStore(db, legacyStore: MemoryPracticeStore());
    final first = _sample();
    await store.save(first);
    final beforeStat = (await db.select(db.practiceStatRows).get()).single;
    final beforeBank = (await db.select(db.practiceBankRows).get()).single;
    final beforeQuestions = await db.select(db.practiceQuestionRows).get();

    final stats = Map<String, PracticeQuestionStats>.of(first.stats);
    stats[statsKey('b1', 'q1')] = stats[statsKey('b1', 'q1')]!.copyWith(
      attempts: 3,
      lastAnswer: 'B',
    );
    await store.save(first.copyWith(stats: stats));

    final afterStat = (await db.select(db.practiceStatRows).get()).single;
    expect(afterStat.updatedAt, greaterThan(beforeStat.updatedAt));
    final afterBank = (await db.select(db.practiceBankRows).get()).single;
    expect(afterBank.updatedAt, beforeBank.updatedAt);
    final afterQuestions = await db.select(db.practiceQuestionRows).get();
    expect(
      afterQuestions.map((r) => r.updatedAt).toList(),
      beforeQuestions.map((r) => r.updatedAt).toList(),
    );
    final loaded = await store.load();
    expect(loaded.statsFor('b1', 'q1').attempts, 3);
    expect(loaded.statsFor('b1', 'q1').lastAnswer, 'B');
  });

  test('删除题目/题库写墓碑，加载时不再出现，再保存也不会复活', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final store = DriftPracticeStore(db, legacyStore: MemoryPracticeStore());
    final data = _sample();
    await store.save(data);
    final remaining = data.banks.single.copyWith(
      questions: data.banks.single.questions
          .where((q) => q.id == 'q1')
          .toList(growable: false),
    );
    await store.save(data.copyWith(banks: [remaining]));
    final q2 = (await db.select(db.practiceQuestionRows).get()).singleWhere(
      (row) => row.id == 'q2',
    );
    expect(q2.deletedAt, isNotNull);
    var loaded = await store.load();
    expect(loaded.banks.single.questions.map((q) => q.id), ['q1']);

    await store.save(PracticeData.empty);
    final bank = (await db.select(db.practiceBankRows).get()).single;
    expect(bank.deletedAt, isNotNull);
    loaded = await store.load();
    expect(loaded.banks, isEmpty);
    expect(loaded.activeSession, isNull);
    expect(loaded.stats, isEmpty);
  });

  test('首次加载幂等迁移旧 JSON，迁完后不再从旧文件回灌', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final legacy = MemoryPracticeStore(_sample());
    final store = DriftPracticeStore(db, legacyStore: legacy);
    final migrated = await store.load();
    expect(migrated.banks.single.questions.map((q) => q.id), ['q1', 'q2']);
    expect(migrated.statsFor('b1', 'q1').attempts, 2);
    expect(migrated.activeSession?.optionSeed, 42);

    // 迁移后用户删空：旧文件仍在，但不能下次启动又被回灌。
    await store.save(PracticeData.empty);
    final again = await store.load();
    expect(again.banks, isEmpty);
    expect(again.stats, isEmpty);
    expect(again.activeSession, isNull);

    // 已迁过的库，即使旧文件后来变了也不会覆盖新库。
    final changedLegacy = _sample().copyWith(
      banks: [_sample().banks.single.copyWith(title: '旧文件改名')],
    );
    await legacy.save(changedLegacy);
    final reopened = DriftPracticeStore(db, legacyStore: legacy);
    expect((await reopened.load()).banks, isEmpty);
  });

  test('旧库只有行没有迁移标记时先补标记，不回灌 JSON', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final legacy = MemoryPracticeStore(_sample());
    final store = DriftPracticeStore(db, legacyStore: legacy);
    await store.save(_sample());
    // 手工清掉迁移标记，模拟迁移写完数据但进程中断。
    await db
        .into(db.practiceMetaRows)
        .insertOnConflictUpdate(
          PracticeMetaRowsCompanion.insert(
            key: 'legacy_json_migrated_v1',
            value: '',
          ),
        );
    final changed = _sample().copyWith(
      banks: [_sample().banks.single.copyWith(title: '不应回灌')],
    );
    await legacy.save(changed);
    final reopened = DriftPracticeStore(db, legacyStore: legacy);
    final loaded = await reopened.load();
    expect(loaded.banks.single.title, 'SQLite 测试');
  });
}
