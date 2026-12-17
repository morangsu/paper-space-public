import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/practice/practice_database.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_sqlite_store.dart';
import 'package:paper_space/features/practice/practice_store.dart';
import 'package:paper_space/features/practice/practice_sync_secret_store.dart';
import 'package:paper_space/features/practice/practice_sync_service.dart';
import 'package:paper_space/features/practice/practice_sync_settings.dart';
import 'package:paper_space/features/sync/sync_crypto.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_provider.dart';

PracticeData _sample({
  int attempts = 1,
  List<String> images = const ['data:image/png;base64,AAAA'],
}) => PracticeData(
  banks: [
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
          images: images,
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

PracticeBank _extraBank(String id, String title) => PracticeBank(
  id: id,
  title: title,
  source: '',
  createdAt: 2000,
  questions: const [
    PracticeQuestion(
      id: 'q1',
      chapter: '第一章',
      type: PracticeQuestionType.judge,
      stem: '2+2=4',
      judgeAnswer: true,
    ),
  ],
);

class _SharedCloud {
  final Map<String, String> files = {};
  int writes = 0;
}

class _FakeProvider implements SyncProvider, SyncPackageDeleter {
  _FakeProvider(this.cloud, this.name);

  final _SharedCloud cloud;
  final String name;
  bool ready = true;
  Future<void> Function()? beforeRead;

  @override
  String get id => name;

  @override
  String get label => name;

  @override
  Future<bool> isReady() async => ready;

  @override
  Future<List<SyncStoredPackage>> readAll() async {
    final gate = beforeRead;
    if (gate != null) await gate();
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

  @override
  Future<void> deletePackage(String deviceId) async {
    cloud.files.remove(deviceId);
  }
}

class _Barrier {
  _Barrier(this.parties);

  final int parties;
  int _count = 0;
  Completer<void>? _gate;

  Future<void> wait() {
    final gate = _gate ??= Completer<void>();
    _count++;
    if (_count >= parties) {
      _gate = null;
      _count = 0;
      gate.complete();
    }
    return gate.future;
  }
}

Future<Map<String, dynamic>> _openPackage(
  String text,
  String passphrase,
) async {
  final envelope = decodeSyncEnvelope(text);
  final clear = await openSyncPayload(
    passphrase: passphrase,
    envelope: envelope,
  );
  return Map<String, dynamic>.from(jsonDecode(utf8.decode(clear)) as Map);
}

String _largePngBase64() {
  final bytes = <int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
    for (var i = 0; i < 60 * 1024; i++) i % 251,
  ];
  return base64Encode(bytes);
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
  test('双设备双向同步：题库/题目文本/统计合并，图片与断点/AI 设置不跨设备', () async {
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
    expect(loadedB.banks.single.questions[0].images, isEmpty);
    expect((await a.store.load()).banks.single.questions[0].images, [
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
    expect(reloaded.incremental, isTrue);
    expect(reloaded.autoSync, isFalse);
    expect(reloaded.hasStoredPassphrase, isFalse);

    await repo.saveIncremental(false);
    expect((await repo.load()).incremental, isFalse);
    await repo.saveIncremental(true);
    expect((await repo.load()).incremental, isTrue);

    await expectLater(
      repo.saveAutoSync(true, passphrase: '12345'),
      throwsA(isA<ArgumentError>()),
    );
    await repo.saveAutoSync(true, passphrase: 'auto-sync-secret');
    var auto = await repo.load();
    expect(auto.autoSync, isTrue);
    expect(auto.hasStoredPassphrase, isTrue);
    expect(await secrets.readPassphrase(), 'auto-sync-secret');
    final metaAfterAuto = await db.select(db.practiceMetaRows).get();
    expect(
      metaAfterAuto.any((row) => row.value.contains('auto-sync-secret')),
      isFalse,
    );

    await repo.saveAutoSync(false);
    auto = await repo.load();
    expect(auto.autoSync, isFalse);
    expect(auto.hasStoredPassphrase, isFalse);
    expect(await secrets.readPassphrase(), isNull);
  });

  test('增量只发变化统计；大图片不进入同步包', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    final large = _largePngBase64();
    final image = 'data:image/png;base64,$large';
    await a.store.save(_sample(images: [image]));

    final firstA = await a.service().syncNow(passphrase: 'shared-secret');
    expect(firstA.pushed, isTrue);
    expect(firstA.incremental, isFalse);
    final aid = (await a.repo.load()).deviceId;
    final packageA1 = await _openPackage(cloud.files[aid]!, 'shared-secret');
    expect(packageA1['seq'], 1);
    expect(packageA1['incremental'], isFalse);
    final q1Row = Map<String, dynamic>.from(
      (packageA1['questions'] as List).firstWhere((r) => r['id'] == 'q1')
          as Map,
    );
    final q1Payload = Map<String, dynamic>.from(
      jsonDecode(q1Row['payload'] as String) as Map,
    );
    expect(q1Payload.containsKey('images'), isFalse);
    expect(q1Payload['stem'], '1+1=?');
    // 大图 base64 不应出现在密文包或明文包中，包大小应回到纯文本量级。
    expect(cloud.files[aid]!.contains(large.substring(0, 64)), isFalse);
    expect(cloud.files[aid]!.length, lessThan(10000));
    expect(cloud.files, hasLength(1));
    expect((await a.store.load()).banks.single.questions.first.images, [image]);

    final firstB = await b.service().syncNow(passphrase: 'shared-secret');
    expect(firstB.questionsChanged, 2);
    expect((await b.store.load()).banks.single.questions.first.images, isEmpty);

    // 让双方建立各自的 baseline/ack。
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');

    // 只改 B 的统计：增量包应只带 1 行统计。
    final bData = await b.store.load();
    final stats = Map<String, PracticeQuestionStats>.of(bData.stats);
    stats[statsKey('b1', 'q1')] = stats[statsKey('b1', 'q1')]!.copyWith(
      attempts: 2,
      correct: 2,
    );
    await b.store.save(bData.copyWith(stats: stats));
    final reportB = await b.service().syncNow(passphrase: 'shared-secret');
    expect(reportB.incremental, isTrue);
    expect(reportB.rowsSent, 1);
    final bid = (await b.repo.load()).deviceId;
    final packageB = await _openPackage(cloud.files[bid]!, 'shared-secret');
    expect(packageB['incremental'], isTrue);
    expect(packageB['base_seq'], isA<int>());
    expect(packageB['banks'], isEmpty);
    expect(packageB['questions'], isEmpty);
    expect(packageB['stats'], hasLength(1));
    final statRow = Map<String, dynamic>.from(
      (packageB['stats'] as List).single as Map,
    );
    expect(statRow['question_id'], 'q1');
    expect(statRow['payload'], contains('"attempts":2'));

    final mergeA = await a.service().syncNow(passphrase: 'shared-secret');
    expect(mergeA.peersMerged, 1);
    expect((await a.store.load()).statsFor('b1', 'q1').attempts, 2);
  });

  test('进度关闭时只同步纯文本题目，重新开启后重新合并对端统计', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    await a.store.save(_sample());
    await a.service().syncNow(passphrase: 'shared-secret');

    await b.repo.saveSyncProgress(false);
    final firstB = await b.service().syncNow(passphrase: 'shared-secret');
    expect(firstB.questionsChanged, 2);
    expect(firstB.statsChanged, 0);
    expect((await b.store.load()).stats, isEmpty);
    final bid = (await b.repo.load()).deviceId;
    final offPackage = await _openPackage(cloud.files[bid]!, 'shared-secret');
    expect(offPackage['questions'], hasLength(2));
    expect(offPackage['stats'], isEmpty);

    await b.repo.saveSyncProgress(true);
    await b.service().resetPeerMergeHistory();
    final onB = await b.service().syncNow(passphrase: 'shared-secret');
    expect(onB.peersMerged, 1);
    expect(onB.statsChanged, 1);
    expect((await b.store.load()).statsFor('b1', 'q1').attempts, 1);
  });

  test('纯文本合并保留本机图片，远端文字更新不会覆盖本地媒体', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    const localImage = 'data:image/png;base64,AAAA';
    final bSource = _sample(images: const [localImage]);
    await b.store.save(bSource);
    await b.db
        .into(b.db.practiceQuestionRows)
        .insertOnConflictUpdate(
          PracticeQuestionRowsCompanion(
            bankId: const Value('b1'),
            id: const Value('q1'),
            ord: const Value(0),
            payloadJson: Value(
              jsonEncode(bSource.banks.single.questions.first.toJson()),
            ),
            updatedAt: const Value(1000),
            deletedAt: const Value<int?>(null),
          ),
        );

    final aSource = _sample(images: const []);
    final bank = aSource.banks.single;
    final changedBank = bank.copyWith(
      questions: [
        bank.questions[0].copyWith(stem: '新题干：2+2=?', images: const []),
        bank.questions[1],
      ],
    );
    await a.store.save(aSource.copyWith(banks: [changedBank]));
    await a.db
        .into(a.db.practiceQuestionRows)
        .insertOnConflictUpdate(
          PracticeQuestionRowsCompanion(
            bankId: const Value('b1'),
            id: const Value('q1'),
            ord: const Value(0),
            payloadJson: Value(
              jsonEncode(changedBank.questions.first.toJson()),
            ),
            updatedAt: const Value(2000),
            deletedAt: const Value<int?>(null),
          ),
        );

    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');
    final loadedB = await b.store.load();
    final q1 = loadedB.banks.single.questions.first;
    expect(q1.stem, '新题干：2+2=?');
    expect(q1.images, [localImage]);
  });

  test('口令轮换：合并旧包后清理远端，旧口令失效、新口令可继续同步', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    await a.store.save(_sample());
    await a.service().syncNow(passphrase: 'old-secret');
    await b.service().syncNow(passphrase: 'old-secret');

    final bData = await b.store.load();
    final stats = Map<String, PracticeQuestionStats>.of(bData.stats);
    stats[statsKey('b1', 'q1')] = stats[statsKey('b1', 'q1')]!.copyWith(
      attempts: 2,
      correct: 2,
    );
    await b.store.save(bData.copyWith(stats: stats));
    await b.service().syncNow(passphrase: 'old-secret');
    final aid = (await a.repo.load()).deviceId;
    final bid = (await b.repo.load()).deviceId;
    expect(cloud.files.keys.toSet(), {aid, bid});

    await a.repo.saveAutoSync(true, passphrase: 'old-secret');
    final rotation = await a.service().rotatePassphrase(
      oldPassphrase: 'old-secret',
      newPassphrase: 'new-secret',
    );
    expect(rotation.packagesRead, 2);
    expect(rotation.peersMerged, 1);
    expect((await a.store.load()).statsFor('b1', 'q1').attempts, 2);
    expect(cloud.files.keys.toSet(), {aid});
    final newPackage = await _openPackage(cloud.files[aid]!, 'new-secret');
    expect(newPackage['format_version'], practiceFormatVersion);
    await expectLater(
      _openPackage(cloud.files[aid]!, 'old-secret'),
      throwsA(isA<SyncPassphraseException>()),
    );
    expect(await a.repo.readStoredPassphrase(), 'new-secret');

    await expectLater(
      b.service().syncNow(passphrase: 'old-secret'),
      throwsA(isA<SyncPassphraseException>()),
    );
    final bNew = await b.service().syncNow(passphrase: 'new-secret');
    expect(bNew.peersMerged, 1);
    final aNew = await a.service().syncNow(passphrase: 'new-secret');
    expect(aNew.peersMerged, 1);
    expect((await b.store.load()).statsFor('b1', 'q1').attempts, 2);
    expect(cloud.files.keys.toSet(), {aid, bid});
  });

  test('增量包缺少基线时跳过并回退全量，新设备仍能拿到数据', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    await a.store.save(_sample());
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');

    final c = _deviceFor(cloud);
    final firstC = await c.service().syncNow(passphrase: 'shared-secret');
    expect(firstC.peersMerged, 0);
    expect(firstC.pushed, isTrue);
    expect(firstC.incremental, isFalse);
    expect(firstC.warnings.join(' '), contains('基线'));
    final cid = (await c.repo.load()).deviceId;
    final cPackage = await _openPackage(cloud.files[cid]!, 'shared-secret');
    expect(cPackage['incremental'], isFalse);

    // A 发现新设备 C 没有可用的旧基线：本机也必须回到全量。
    final aReport = await a.service().syncNow(passphrase: 'shared-secret');
    expect(aReport.incremental, isFalse);
    final aid = (await a.repo.load()).deviceId;
    final aPackage = await _openPackage(cloud.files[aid]!, 'shared-secret');
    expect(aPackage['incremental'], isFalse);

    final secondC = await c.service().syncNow(passphrase: 'shared-secret');
    expect(secondC.peersMerged, greaterThanOrEqualTo(1));
    expect((await c.store.load()).banks, hasLength(1));
  });

  test('两台设备同时同步：屏障强制并发读写后仍收敛、不丢新增题库', () async {
    final cloud = _SharedCloud();
    final a = _deviceFor(cloud);
    final b = _deviceFor(cloud);
    await a.store.save(_sample());
    await a.service().syncNow(passphrase: 'shared-secret'); // A1
    await b.service().syncNow(passphrase: 'shared-secret'); // B1
    await a.service().syncNow(passphrase: 'shared-secret'); // A2 (ack)
    await b.service().syncNow(passphrase: 'shared-secret'); // B2 (ack)

    final aData = await a.store.load();
    final bData = await b.store.load();
    await a.store.save(
      aData.copyWith(banks: [...aData.banks, _extraBank('a-add', 'A新增')]),
    );
    await b.store.save(
      bData.copyWith(banks: [...bData.banks, _extraBank('b-add', 'B新增')]),
    );

    final barrier = _Barrier(2);
    a.provider.beforeRead = barrier.wait;
    b.provider.beforeRead = barrier.wait;
    final reports = await Future.wait([
      a.service().syncNow(passphrase: 'shared-secret'),
      b.service().syncNow(passphrase: 'shared-secret'),
    ]);
    a.provider.beforeRead = null;
    b.provider.beforeRead = null;
    expect(reports[0].pushed, isTrue);
    expect(reports[1].pushed, isTrue);

    // 并发轮次里双方都只读到旧包；再各同步一次交换新包。
    await a.service().syncNow(passphrase: 'shared-secret');
    await b.service().syncNow(passphrase: 'shared-secret');
    final aIds = (await a.store.load()).banks.map((bank) => bank.id).toSet();
    final bIds = (await b.store.load()).banks.map((bank) => bank.id).toSet();
    expect(aIds, containsAll(<String>['b1', 'a-add', 'b-add']));
    expect(bIds, aIds);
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
