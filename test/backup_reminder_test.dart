import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/cards/card_repository_impl.dart';
import 'package:paper_space/features/decks/deck_repository_impl.dart';
import 'package:paper_space/features/settings/settings_repository.dart';

Future<void> _pumpFrames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<AppDatabase> _boot(WidgetTester tester, {int? lastBackupAt}) async {
  tester.view.physicalSize = const Size(360, 800) * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  final deck = await DriftDeckRepository(db).createDeck('备份测试');
  await DriftCardRepository(db)
      .createBasicCard(deckId: deck.id, front: '问题', back: '答案');
  if (lastBackupAt != null) {
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: 'last_backup_at',
            value: '$lastBackupAt',
          ),
        );
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PaperSpaceApp(),
    ),
  );
  await _pumpFrames(tester);
  appRouter.go('/overview');
  await _pumpFrames(tester);
  return db;
}

void main() {
  test('last_backup_at 持久化往返', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = DriftSettingsRepository(db);
    await repo.save(const AppSettings(lastBackupAt: 1700000000000));
    expect((await repo.load()).lastBackupAt, 1700000000000);
  });

  testWidgets('有卡片且没有备份时，总览显示提醒并可进入数据页', (tester) async {
    await _boot(tester);
    expect(
      find.byKey(const ValueKey('overview-backup-reminder')),
      findsOneWidget,
    );
    expect(find.text('还没有导出过数据备份'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('overview-backup-action')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('overview-backup-action')));
    await _pumpFrames(tester);
    expect(find.text('数据与隐私'), findsWidgets);
    expect(find.text('导出备份包'), findsOneWidget);
  });

  testWidgets('最近 14 天内备份过时不显示提醒', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _boot(tester, lastBackupAt: now);
    expect(
      find.byKey(const ValueKey('overview-backup-reminder')),
      findsNothing,
    );
  });
}
