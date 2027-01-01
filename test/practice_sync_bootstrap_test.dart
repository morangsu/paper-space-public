import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_store.dart';
import 'package:paper_space/features/practice/practice_sync_bootstrap.dart';
import 'package:paper_space/features/practice/practice_sync_secret_store.dart';
import 'package:paper_space/features/practice/practice_sync_service.dart';
import 'package:paper_space/features/practice/practice_sync_settings.dart';

class _CountingSyncService extends PracticeSyncService {
  _CountingSyncService(super.db, super.settings);

  int calls = 0;
  String? passphrase;

  @override
  Future<PracticeSyncReport> syncNow({required String passphrase}) async {
    calls++;
    this.passphrase = passphrase;
    return PracticeSyncReport(
      at: DateTime.utc(2026, 12, 17),
      peersMerged: 0,
      peersSkipped: 0,
      banksChanged: 0,
      questionsChanged: 0,
      statsChanged: 0,
      bytesUploaded: 0,
      pushed: false,
    );
  }
}

void main() {
  testWidgets('主壳挂载的 PracticeSyncBootstrap 会按设置执行一次自动同步', (tester) async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    final repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    await repo.saveMedium('folder');
    await repo.saveAutoSync(true, passphrase: 'auto-key');
    final service = _CountingSyncService(db, repo);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceDatabaseProvider.overrideWithValue(db),
          practiceSyncSecretStoreProvider.overrideWithValue(secrets),
          practiceStoreProvider.overrideWithValue(MemoryPracticeStore()),
          practiceSyncServiceProvider.overrideWithValue(service),
        ],
        child: const MaterialApp(
          home: PracticeSyncBootstrap(child: Scaffold(body: Text('boot'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(service.passphrase, 'auto-key');
    expect(find.text('boot'), findsOneWidget);
  });

  testWidgets('未存口令时只做一次安全存储探测，不打开刷题库、不触发同步', (tester) async {
    final secrets = InMemoryPracticeSyncSecretStore();
    var opened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceSyncSecretStoreProvider.overrideWithValue(secrets),
          practiceDatabaseProvider.overrideWith((ref) {
            opened = true;
            throw StateError('不应打开刷题数据库');
          }),
        ],
        child: const MaterialApp(
          home: PracticeSyncBootstrap(child: Scaffold(body: Text('boot'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(opened, isFalse);
    expect(find.text('boot'), findsOneWidget);
  });

  testWidgets('同一 App 运行内主壳重建不会重复执行启动刷题同步', (tester) async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    final repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    await repo.saveMedium('folder');
    await repo.saveAutoSync(true, passphrase: 'auto-key');
    final service = _CountingSyncService(db, repo);
    final show = ValueNotifier(true);
    addTearDown(show.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          practiceDatabaseProvider.overrideWithValue(db),
          practiceSyncSecretStoreProvider.overrideWithValue(secrets),
          practiceStoreProvider.overrideWithValue(MemoryPracticeStore()),
          practiceSyncServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (context, visible, _) => visible
                ? const PracticeSyncBootstrap(
                    key: ValueKey('boot'),
                    child: Scaffold(body: Text('boot')),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, 1);

    show.value = false;
    await tester.pumpAndSettle();
    show.value = true;
    await tester.pumpAndSettle();
    expect(service.calls, 1, reason: '重新挂载主壳不应再次执行启动同步');
  });
}
