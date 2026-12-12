import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/sync/folder_sync_provider.dart';
import 'package:paper_space/features/sync/sync_models.dart';
import 'package:paper_space/features/sync/sync_provider.dart';
import 'package:paper_space/features/sync/sync_service.dart';

void main() {
  late Directory tmp;
  late AppDatabase a;
  late AppDatabase b;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('paper_sync_');
    a = AppDatabase.inMemory();
    b = AppDatabase.inMemory();
  });

  tearDown(() async {
    await a.close();
    await b.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<int> seed(AppDatabase db) async {
    final deckId = await db.into(db.decks).insert(DecksCompanion.insert(name: '日语', createdAt: 1));
    final noteId = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"问","back":"答"}',
            source: 'seed',
            createdAt: 1000,
            updatedAt: 1000,
            uid: const Value('uid-a'),
          ),
        );
    await db.into(db.cards).insert(
          CardsCompanion.insert(noteId: noteId, deckId: deckId, ord: 0, state: 2, due: 100),
        );
    return deckId;
  }

  FolderSyncProvider provider() => FolderSyncProvider(directoryPath: tmp.path);

  test('A 推送 → B 合并 → B 再推送 → A 合并', () async {
    await seed(a);
    final pushA = await SyncService(a).pushNow(passphrase: 'secret123', provider: provider());
    expect(pushA.bytes, greaterThan(0));
    final files = tmp.listSync().whereType<File>().toList();
    expect(files.length, 1);
    expect(files.single.path, endsWith('.sync.json'));

    final pullB = await SyncService(b).pullNow(passphrase: 'secret123', provider: provider());
    expect(pullB.report.notesAdded, 1);
    final bNotes = await b.select(b.notes).get();
    expect(bNotes.single.uid, 'uid-a');

    final bDeckId = (await b.select(b.decks).getSingle()).id;
    await b.into(b.notes).insert(
          NotesCompanion.insert(
            deckId: bDeckId,
            modelType: 'basic',
            fieldsJson: '{"front":"B 新增","back":"x"}',
            source: 'seed',
            createdAt: 2000,
            updatedAt: 2000,
            uid: const Value('uid-b'),
          ),
        );
    await SyncService(b).pushNow(passphrase: 'secret123', provider: provider());

    final pullA = await SyncService(a).pullNow(passphrase: 'secret123', provider: provider());
    expect(pullA.report.notesAdded, 1);
    expect((await a.select(a.notes).get()).length, 2);
    expect(pullA.peer.deviceName, isNotEmpty);
  });

  test('口令不一致 → SyncPassphraseException', () async {
    await seed(a);
    await SyncService(a).pushNow(passphrase: 'secret123', provider: provider());
    await expectLater(
      SyncService(b).pullNow(passphrase: 'other-pass-1', provider: provider()),
      throwsA(isA<SyncPassphraseException>()),
    );
  });

  test('口令太短直接拒绝', () async {
    await expectLater(
      SyncService(b).pullNow(passphrase: '123', provider: provider()),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('目录里没有包时给出明确提示', () async {
    await expectLater(
      SyncService(b).pullNow(passphrase: 'secret123', provider: provider()),
      throwsA(isA<SyncIoException>()),
    );
  });
}
