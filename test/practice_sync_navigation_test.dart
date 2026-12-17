import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_store.dart';
import 'package:paper_space/features/practice/practice_sync_secret_store.dart';

void main() {
  testWidgets('刷题页「更多」菜单可进入独立刷题同步页', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final practiceDb = PracticeDatabase.inMemory();
    addTearDown(practiceDb.close);
    final store = MemoryPracticeStore();
    final secrets = InMemoryPracticeSyncSecretStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          practiceStoreProvider.overrideWithValue(store),
          practiceDatabaseProvider.overrideWithValue(practiceDb),
          practiceSyncSecretStoreProvider.overrideWithValue(secrets),
        ],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.go('/practice');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('独立于 FSRS · 临时高强度刷题'), findsOneWidget);
    await tester.tap(find.byTooltip('更多'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('刷题同步'), findsOneWidget);
    await tester.tap(find.text('刷题同步'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('独立于 FSRS · 独立账号/Token/口令'), findsOneWidget);
    expect(find.text('云端账号 / Token'), findsOneWidget);
  });
}
