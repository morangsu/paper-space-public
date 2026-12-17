import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_startup_sync.dart';
import 'package:paper_space/features/practice/practice_sync_secret_store.dart';
import 'package:paper_space/features/practice/practice_sync_service.dart';
import 'package:paper_space/features/practice/practice_sync_settings.dart';
import 'package:paper_space/features/sync/sync_provider.dart';

class _RecordingService extends PracticeSyncService {
  _RecordingService(super.db, super.settings);

  int calls = 0;
  String? passphrase;
  Object? error;

  @override
  Future<PracticeSyncReport> syncNow({required String passphrase}) async {
    calls++;
    this.passphrase = passphrase;
    if (error != null) throw error!;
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
  late PracticeDatabase db;
  late InMemoryPracticeSyncSecretStore secrets;
  late PracticeSyncSettingsRepository repo;
  late _RecordingService service;
  var prepareCalls = 0;

  setUp(() {
    db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    secrets = InMemoryPracticeSyncSecretStore();
    repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    service = _RecordingService(db, repo);
    prepareCalls = 0;
  });

  Future<void> prepare() async => prepareCalls++;

  test('未开启自动同步：不准备数据、不访问同步服务', () async {
    final outcome = await runStartupPracticeSync(
      settingsRepo: repo,
      service: service,
      prepare: prepare,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.skippedReason, 'auto-sync-off');
    expect(prepareCalls, 0);
    expect(service.calls, 0);
  });

  test('介质未配置：跳过', () async {
    await repo.saveAutoSync(true, passphrase: 'auto-secret');
    final outcome = await runStartupPracticeSync(
      settingsRepo: repo,
      service: service,
      prepare: prepare,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.skippedReason, 'medium-not-configured');
    expect(prepareCalls, 0);
    expect(service.calls, 0);
  });

  test('自动同步已开但安全存储无口令：跳过', () async {
    await repo.saveMedium('folder');
    await repo.saveAutoSync(true, passphrase: 'auto-secret');
    await repo.clearStoredPassphrase();
    final outcome = await runStartupPracticeSync(
      settingsRepo: repo,
      service: service,
      prepare: prepare,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.skippedReason, 'no-stored-passphrase');
    expect(prepareCalls, 0);
    expect(service.calls, 0);
  });

  test('开启且口令已存：先 prepare/迁移，再用存的口令同步一次', () async {
    await repo.saveMedium('folder');
    await repo.saveAutoSync(true, passphrase: 'auto-session-key');
    final outcome = await runStartupPracticeSync(
      settingsRepo: repo,
      service: service,
      prepare: prepare,
    );
    expect(outcome.ran, isTrue);
    expect(outcome.error, isNull);
    expect(outcome.report, isNotNull);
    expect(prepareCalls, 1);
    expect(service.calls, 1);
    expect(service.passphrase, 'auto-session-key');
  });

  test('同步抛错只退出本次任务并保留错误，不影响后续启动', () async {
    await repo.saveMedium('folder');
    await repo.saveAutoSync(true, passphrase: 'auto-session-key');
    service.error = const SyncIoException('offline');
    final outcome = await runStartupPracticeSync(
      settingsRepo: repo,
      service: service,
      prepare: prepare,
    );
    expect(outcome.ran, isFalse);
    expect(outcome.error, isA<SyncIoException>());
    expect(prepareCalls, 1);
    expect(service.calls, 1);
  });

  test('loadForSync 只读取当前介质的凭据，且不读取同步口令', () async {
    final counting = _CountingSecretStore();
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final repository = PracticeSyncSettingsRepository(db, secrets: counting);
    await repository.saveMedium('webdav');
    await repository.saveWebDav(
      url: 'https://dav.example.com/dav/',
      user: 'me',
      password: 'webdav-pass',
      directory: 'practice',
    );
    await repository.saveGithub(
      repo: 'me/practice',
      branch: 'main',
      directory: 'practice',
      token: 'github-token',
    );
    await repository.saveAutoSync(true, passphrase: 'stored-secret');
    counting.reset();

    final settings = await repository.loadForSync();
    expect(settings.webdavPassword, 'webdav-pass');
    expect(settings.githubToken, isEmpty);
    expect(counting.webdavReads, 1);
    expect(counting.githubReads, 0);
    expect(counting.giteeReads, 0);
    expect(counting.passphraseReads, 0);
  });
}

class _CountingSecretStore extends InMemoryPracticeSyncSecretStore {
  int webdavReads = 0;
  int githubReads = 0;
  int giteeReads = 0;
  int passphraseReads = 0;

  void reset() {
    webdavReads = 0;
    githubReads = 0;
    giteeReads = 0;
    passphraseReads = 0;
  }

  @override
  Future<String?> readWebDavPassword() {
    webdavReads++;
    return super.readWebDavPassword();
  }

  @override
  Future<String?> readHostToken(String host) {
    if (host == 'github') githubReads++;
    if (host == 'gitee') giteeReads++;
    return super.readHostToken(host);
  }

  @override
  Future<String?> readPassphrase() {
    passphraseReads++;
    return super.readPassphrase();
  }
}
