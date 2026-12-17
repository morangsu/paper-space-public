import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_sqlite_store.dart';
import 'package:paper_space/features/practice/practice_store.dart';
import 'package:paper_space/features/practice/practice_sync_secret_store.dart';
import 'package:paper_space/features/practice/practice_sync_service.dart';
import 'package:paper_space/features/practice/practice_sync_settings.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_provider.dart';

PracticeData _sample({int attempts = 1}) => PracticeData(
  banks: const [
    PracticeBank(
      id: 'b1',
      title: '同步题库',
      source: '源.pdf',
      createdAt: 1000,
      questions: [
        PracticeQuestion(
          id: 'q1',
          chapter: '第一章',
          type: PracticeQuestionType.single,
          stem: '1+1=?',
          options: ['1', '2'],
          correctOptions: [1],
          images: ['data:image/png;base64,AAAA'],
        ),
        PracticeQuestion(
          id: 'q2',
          chapter: '第一章',
          type: PracticeQuestionType.judge,
          stem: '2+2=4',
          judgeAnswer: true,
        ),
      ],
    ),
  ],
  stats: {
    statsKey('b1', 'q1'): PracticeQuestionStats(
      attempts: attempts,
      correct: attempts,
      lastAnswer: 'B',
    ),
  },
  aiReasoningEffort: 'high',
  activeSession: const PracticeActiveSession(
    bankId: 'b1',
    questionIds: ['q1', 'q2'],
    index: 0,
    optionSeed: 7,
  ),
);

class _SharedCloud {
  final Map<String, String> files = {};
  int writes = 0;
}

class _FakeProvider implements SyncProvider {
  _FakeProvider(this.cloud, this.name);

  final _SharedCloud cloud;
  final String name;
  bool ready = true;

  @override
  String get id => name;

  @override
  String get label => name;

  @override
  Future<bool> isReady() async => ready;

  @override
  Future<List<SyncStoredPackage>> readAll() async {
    final result = <SyncStoredPackage>[];
    for (final text in cloud.files.values) {
      final info = SyncRemoteInfo.tryParse(text);
      if (info != null) result.add(SyncStoredPackage(info: info, text: text));
    }
    result.sort((a, b) => b.info.exportedAt.compareTo(a.info.exportedAt));
    return result;
  }

  @override
  Future<void> writeLocal(String deviceId, String text) async {
    cloud.files[deviceId] = text;
    cloud.writes++;
  }
}

class _Device {
  _Device(this.db, this.store, this.repo, this.cloud)
    : provider = _FakeProvider(cloud, 'device');

  final PracticeDatabase db;
  final DriftPracticeStore store;
  final PracticeSyncSettingsRepository repo;
  final _SharedCloud cloud;
  final _FakeProvider provider;

  PracticeSyncService service() =>
      PracticeSyncService(db, repo, providerFactory: (_) async => provider);
}

_Device _deviceFor(_SharedCloud cloud) {
  final db = PracticeDatabase.inMemory();
  addTearDown(db.close);
  final repo = PracticeSyncSettingsRepository(
    db,
    secrets: InMemoryPracticeSyncSecretStore(),
  );
  return _Device(
    db,
    DriftPracticeStore(db, legacyStore: MemoryPracticeStore()),
    repo,
    cloud,
  );
}

void main() {
  test('双设备双向同步：题库/题目/图片/统计合并，断点与 AI 设置不跨设备', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    await a.store.save(_sample());

    final pushA = await a.service().syncNow(passphrase: 'shared-secret');
    expect(pushA.peersMerged, 0);
    expect(pushA.bytesUploaded, greaterThan(0));
    expect(cloud.files, hasLength(1));
    final pushedEnvelope = decodeSyncEnvelope(cloud.files.values.single);
    expect(pushedEnvelope.scope, syncScopePractice);
    expect(
      SyncRemoteInfo.fromEnvelope(pushedEnvelope).summary,
      contains('1 个题库'),
    );

    final pullB = await b.service().syncNow(passphrase: 'shared-secret');
    expect(pullB.peersMerged, 1);
    expect(pullB.banksChanged, 1);
    expect(pullB.questionsChanged, 2);
    expect(pullB.statsChanged, 1);
    var loadedB = await b.store.load();
    expect(loadedB.banks.single.title, '同步题库');
    expect(loadedB.banks.single.questions.map((q) => q.id), ['q1', 'q2']);
    expect(loadedB.banks.single.questions[0].images, [
      'data:image/png;base64,AAAA',
    ]);
    expect(loadedB.statsFor('b1', 'q1').attempts, 1);
    expect(loadedB.aiReasoningEffort, '');
    expect(loadedB.activeSession, isNull);

    // B 上继续作答，再反向同步给 A；A 的本地断点不应被覆盖。
    final concept = await b.store.load();
    final stats = Map<String, PracticeQuestionStats>.of(concept.stats);
    stats[statsKey('b1', 'q1')] = const PracticeQuestionStats(
      attempts: 2,
      correct: 2,
      lastAnswer: 'B',
    );
    await b.store.save(concept.copyWith(stats: stats, aiReasoningEffort: ''));
    await b.service().syncNow(passphrase: 'shared-secret');
    final pullA = await a.service().syncNow(passphrase: 'shared-secret');
    expect(pullA.peersMerged, 1);
    expect(pullA.statsChanged, 1);
    final loadedA = await a.store.load();
    expect(loadedA.statsFor('b1', 'q1').attempts, 2);
    expect(loadedA.activeSession?.optionSeed, 7);
    expect(loadedA.aiReasoningEffort, 'high');
    expect(await b.store.load().then((d) => d.aiReasoningEffort), '');
  });

  test('删除以墓碑同步：对端删除后不会再被旧数据复活', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    final data = _sample();
    await a.store.save(data);
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');
    expect((await b.store.load()).banks.single.questions, hasLength(2));

    final bank = data.banks.single;
    await a.store.save(
      data.copyWith(
        banks: [
          bank.copyWith(
            questions: bank.questions
                .where((q) => q.id == 'q1')
                .toList(growable: false),
          ),
        ],
      ),
    );
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');
    var loadedB = await b.store.load();
    expect(loadedB.banks.single.questions.map((q) => q.id), ['q1']);
    final q2 = (await b.db.select(b.db.practiceQuestionRows).get()).singleWhere(
      (row) => row.id == 'q2',
    );
    expect(q2.deletedAt, isNotNull);

    // B 再推一次，A 也不能把已删除的 q2 复活。
    await b.service().syncNow(passphrase: 'shared-secret');
    await a.service().syncNow(passphrase: 'shared-secret');
    loadedB = await a.store.load();
    expect(loadedB.banks.single.questions.map((q) => q.id), ['q1']);
  });

  test('相同 updated_at 的冲突按内容确定性裁决，双机不会来回翻', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    Future<void> put(PracticeDatabase db, String title) async {
      await db
          .into(db.practiceBankRows)
          .insertOnConflictUpdate(
            PracticeBankRowsCompanion(
              id: const Value('b1'),
              title: Value(title),
              source: const Value(''),
              ord: const Value(0),
              createdAt: const Value(1000),
              updatedAt: const Value(5000),
              deletedAt: const Value<int?>(null),
            ),
          );
    }

    await put(a.db, 'T-A');
    await put(b.db, 'T-B');
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');
    final bTitle = (await b.store.load()).banks.single.title;
    await a.service().syncNow(passphrase: 'shared-secret');
    final aTitle = (await a.store.load()).banks.single.title;
    expect(bTitle, 'T-B');
    expect(aTitle, bTitle);
  });

  test('口令不一致时拒绝合并且不写回本机包', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    await a.store.save(_sample());
    await a.service().syncNow(passphrase: 'shared-secret');
    final writesBefore = cloud.writes;
    await expectLater(
      b.service().syncNow(passphrase: 'different-secret'),
      throwsA(isA<SyncPassphraseException>()),
    );
    expect(cloud.writes, writesBefore);
    expect((await b.store.load()).banks, isEmpty);
  });

  test('独立配置仓储：凭据只进安全存储，口令不在刷题库与配置里', () async {
    final db = PracticeDatabase.inMemory();
    addTearDown(db.close);
    final secrets = InMemoryPracticeSyncSecretStore();
    final repo = PracticeSyncSettingsRepository(db, secrets: secrets);
    await repo.saveWebDav(
      url: 'https://dav.example.com/dav/',
      user: 'practice-user',
      password: 'very-secret-password',
      directory: 'practice_shop',
    );
    await repo.saveGithub(
      repo: 'me/practice',
      branch: 'main',
      directory: 'practice',
      token: 'ghp_secret_token',
    );
    final loaded = await repo.load();
    expect(loaded.webdavPassword, 'very-secret-password');
    expect(loaded.githubToken, 'ghp_secret_token');
    expect(loaded.webdavDirectory, 'practice_shop');
    expect(loaded.githubRepo, 'me/practice');

    final meta = await db.select(db.practiceMetaRows).get();
    for (final row in meta) {
      expect(row.key, isNot(contains('password')));
      expect(row.value, isNot(contains('very-secret-password')));
      expect(row.value, isNot(contains('ghp_secret_token')));
    }
    expect(await secrets.readWebDavPassword(), 'very-secret-password');
    expect(await secrets.readHostToken('github'), 'ghp_secret_token');

    final id = await repo.ensureDeviceId();
    expect(id, isNotEmpty);
    final again = await repo.ensureDeviceId();
    expect(again, id);
    final reloaded = await repo.load();
    expect(reloaded.deviceName, contains('刷题设备'));
  });

  test('设备未就绪/错误口令不会写远端', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    a.provider.ready = false;
    await expectLater(
      a.service().syncNow(passphrase: 'shared-secret'),
      throwsA(isA<SyncIoException>()),
    );
    expect(cloud.files, isEmpty);
    await expectLater(
      a.service().syncNow(passphrase: '12345'),
      throwsA(isA<ArgumentError>()),
    );
    expect(cloud.files, isEmpty);
  });
}
