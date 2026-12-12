import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/fsrs.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';

/// 真机基线（§7 / P1-7）：取卡 + 日配额 + 评分事务 + 纯引擎单次耗时。
///
/// 用独立库 perf_bench.sqlite（真机文件 + 后台 isolate），跑完删掉，不碰用户数据。
/// 运行：flutter drive --driver=test_driver/integration_test.dart
///       --target=integration_test/perf_test.dart -d 设备ID --profile
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  int pct(List<int> values, double p) {
    final sorted = [...values]..sort();
    final index = ((sorted.length - 1) * p).round();
    return sorted[index];
  }

  final results = <String>[];

  void report(String label, List<int> micros) {
    if (micros.isEmpty) return;
    final max = micros.reduce(math.max);
    final line = 'BENCH $label n=${micros.length} '
        'p50=${(pct(micros, 0.5) / 1000).toStringAsFixed(2)}ms '
        'p95=${(pct(micros, 0.95) / 1000).toStringAsFixed(2)}ms '
        'max=${(max / 1000).toStringAsFixed(2)}ms';
    results.add(line);
    // ignore: avoid_print
    print(
      'BENCH $label n=${micros.length} '
      'p50=${(pct(micros, 0.5) / 1000).toStringAsFixed(2)}ms '
      'p95=${(pct(micros, 0.95) / 1000).toStringAsFixed(2)}ms '
      'max=${(max / 1000).toStringAsFixed(2)}ms',
    );
  }

  testWidgets('真机：取卡 / 评分事务 / 引擎单次耗时', (tester) async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'perf_bench.sqlite'));
    for (final suffix in ['', '-wal', '-shm']) {
      final f = File('${file.path}$suffix');
      if (await f.exists()) await f.delete();
    }
    final db = AppDatabase(openPaperDatabase('perf_bench'));
    addTearDown(() async {
      await db.close();
      for (final suffix in ['', '-wal', '-shm']) {
        final f = File('${file.path}$suffix');
        if (await f.exists()) await f.delete();
      }
    });

    // 1) 造数据：1 个科目 + 400 张 Review 态卡（S/D 有值，避免空指针）。
    final config = DeckConfig(reviewPerDay: 5000, sessionCap: 500, newPerDay: 0, autoBurySiblings: false);
    final deckId = await db.into(db.decks).insert(
          DecksCompanion.insert(
            name: 'perf',
            configJson: Value(jsonEncode(config.toJson())),
            createdAt: 1,
          ),
        );
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      for (var i = 0; i < 400; i++) {
        final noteId = await db.into(db.notes).insert(
              NotesCompanion.insert(
                deckId: deckId,
                modelType: 'basic',
                fieldsJson: '{"front":"Q$i","back":"A$i"}',
                source: 'perf',
                createdAt: 1,
                updatedAt: 1,
              ),
            );
        await db.into(db.cards).insert(
              CardsCompanion.insert(
                noteId: noteId,
                deckId: deckId,
                ord: 0,
                state: 2,
                due: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
                stability: const Value(5.0),
                difficulty: const Value(5.0),
                reps: const Value(3),
                lastReview: Value(now.subtract(const Duration(days: 3)).millisecondsSinceEpoch),
              ),
            );
      }
    });

    // 2) 日配额
    final repo = DriftReviewRepository(db);
    final quotaDurations = <int>[];
    for (var i = 0; i < 30; i++) {
      final sw = Stopwatch()..start();
      await repo.quota(deckId: deckId, now: now);
      quotaDurations.add(sw.elapsedMicroseconds);
    }
    report('quota', quotaDurations);

    // 3) 取卡（含建会话、预留、计数器）：每次取完立刻归还
    final startDurations = <int>[];
    for (var i = 0; i < 20; i++) {
      // 会话 id 由「毫秒 + 科目 + 张数」拼成，同一 now 会撞 UNIQUE；每次挪一分钟。
      final at = now.add(Duration(minutes: i + 1));
      final sw = Stopwatch()..start();
      final session = await repo.startSession(deckId: deckId, now: at);
      startDurations.add(sw.elapsedMicroseconds);
      if (session != null) {
        await repo.finishSession(sessionId: session.sessionId, now: at);
      }
    }
    report('startSession', startDurations);

    // 4) 评分事务：单会话 400 次四档轮转
    final session = await repo.startSession(deckId: deckId, now: now);
    expect(session, isNotNull, reason: '应能取到 400 张卡');
    final grades = [Grade.again, Grade.hard, Grade.good, Grade.easy];
    final submitDurations = <int>[];
    for (var i = 0; i < session!.cardIds.length; i++) {
      final cardId = session.cardIds[i];
      final at = now.add(Duration(minutes: i));
      final sw = Stopwatch()..start();
      await repo.submitReview(
        sessionId: session.sessionId,
        cardId: cardId,
        grade: grades[i % grades.length],
        at: at,
        elapsedMs: 1500,
      );
      submitDurations.add(sw.elapsedMicroseconds);
    }
    report('submitReview', submitDurations);
    await repo.finishSession(sessionId: session.sessionId, now: now);

    // 5) 纯引擎：不进库，只算一次四档
    final engine = createEngine(config);
    final engineDurations = <int>[];
    final snapshot = FsrsCardSnapshot(
      state: CardState.review,
      stepIdx: 0,
      stability: 5,
      difficulty: 5,
      due: now,
      lastReview: now.subtract(const Duration(days: 1)),
    );
    for (var i = 0; i < 200; i++) {
      final sw = Stopwatch()..start();
      engine.review(snapshot, grade: grades[i % grades.length], at: now);
      engineDurations.add(sw.elapsedMicroseconds);
    }
    report('engine.review', engineDurations);

    // 结果同时落盘到应用外置目录，方便 adb 直接取（不依赖日志抓取）。
    final ext = await getExternalStorageDirectory();
    if (ext != null) {
      await ext.create(recursive: true);
      final out = File(p.join(ext.path, 'bench.txt'));
      await out.writeAsString(results.join('\n'));
    }
    expect(submitDurations, isNotEmpty);
  });
}
