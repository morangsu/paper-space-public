import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/review/review_repository_impl.dart';
import 'package:paper_space/features/sync/folder_sync_provider.dart';
import 'package:paper_space/features/sync/sync_provider.dart';
import 'package:paper_space/features/sync/sync_secret_store.dart';
import 'package:paper_space/features/sync/sync_service.dart';
import 'package:paper_space/features/sync/sync_settings.dart';

/// 模拟同步合并：会关闭进行中的复习会话（真实 merge 的 forceAll 行为）。
class _ClosingSyncService extends SyncService {
  _ClosingSyncService(this.db, SyncSettingsRepository settings)
      : super(db, settings: settings);
  final AppDatabase db;
  int pullCalls = 0;

  @override
  Future<SyncPullResult> pullNow({
    required String passphrase,
    required SyncProvider provider,
    bool preserveActiveSessions = false,
  }) async {
    pullCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await DriftReviewRepository(db)
        .closeAllActiveSessions(now: DateTime.now().toUtc(), forceAll: true);
    throw const SyncIoException('fake');
  }

  @override
  Future<SyncPushResult> pushNow({
    required String passphrase,
    required SyncProvider provider,
  }) async {
    throw const SyncIoException('fake');
  }
}

Future<void> _settle(WidgetTester tester, {int times = 8}) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _gradeOne(WidgetTester tester) async {
  expect(find.text('显示答案'), findsWidgets, reason: '应有待答卡片');
  await tester.tap(find.text('显示答案').first);
  await _settle(tester, times: 4);
  expect(find.text('良好'), findsWidgets, reason: '应出现评分按钮');
  await tester.tap(find.text('良好').first);
  await _settle(tester, times: 8);
}

Future<AppDatabase> _seedDb() async {
  final db = AppDatabase.inMemory();
  final now = DateTime.now().toUtc().millisecondsSinceEpoch;
  final deckId = await db.into(db.decks).insert(DecksCompanion.insert(
        name: '连续复习科目',
        createdAt: now,
        configJson: const Value(
          '{"new_per_day":0,"review_per_day":200,"session_cap":2}',
        ),
      ));
  for (var i = 0; i < 4; i++) {
    final noteId = await db.into(db.notes).insert(NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{"front":"问题 $i","back":"答案 $i"}',
          source: 'test',
          createdAt: now,
          updatedAt: now,
          uid: Value('auto-sync-$i'),
        ));
    await db.into(db.cards).insert(CardsCompanion.insert(
          noteId: noteId,
          deckId: deckId,
          ord: 0,
          state: 2,
          due: now - const Duration(hours: 1).inMilliseconds,
          stability: const Value(5.0),
          difficulty: const Value(5.0),
          lastReview: Value(now - const Duration(days: 1).inMilliseconds),
        ));
  }
  await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'));
  return db;
}

void main() {
  testWidgets('开启启动自动同步时，结算后续复习的评分仍生效', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tmp = Directory.systemTemp.createTempSync('paper_continue_sync_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final db = await _seedDb();
    addTearDown(() async => db.close());
    final secrets = InMemorySyncSecretStore();
    final settingsRepo = SyncSettingsRepository(db, secrets: secrets);
    await settingsRepo.saveMedium('folder');
    await settingsRepo.saveScope('progress');
    await settingsRepo.saveAutoSync(true, passphrase: 'secret123');
    final service = _ClosingSyncService(db, settingsRepo);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncSettingsRepositoryProvider.overrideWithValue(settingsRepo),
        syncServiceProvider.overrideWithValue(service),
        syncProviderResolverProvider.overrideWithValue(
          (_) async => FolderSyncProvider(directoryPath: tmp.path),
        ),
      ],
      child: const PaperSpaceApp(),
    ));
    await _settle(tester, times: 10);
    expect(service.pullCalls, 1, reason: '主壳首次挂载应执行一次启动同步');
    await _settle(tester, times: 6);

    appRouter.go('/review');
    await _settle(tester, times: 12);
    final initialLogs = (await db.select(db.reviewLogs).get()).length;
    await _gradeOne(tester);
    await _gradeOne(tester);
    expect(find.text('继续复习'), findsNothing, reason: '有下一批时不应到结算页');
    expect(find.text('显示答案'), findsWidgets, reason: '应直接继续下一批');
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/review');
    expect(service.pullCalls, 1, reason: '同一 App 运行内不应重跑启动同步');
    await _gradeOne(tester);
    final afterContinue = (await db.select(db.reviewLogs).get()).length;
    expect(afterContinue, initialLogs + 3, reason: '续批后的评分应落库');
    // 最后一批评完、没有下一批时才进结算页。
    await _gradeOne(tester);
    expect(find.text('继续复习'), findsOneWidget, reason: '没有下一批才到结算页');
    await tester.tap(find.text('继续复习'));
    await _settle(tester, times: 12);
    expect(service.pullCalls, 1, reason: '结算页返回主壳不应重跑启动同步');
    await tester.pump(const Duration(seconds: 11));
  });
}
