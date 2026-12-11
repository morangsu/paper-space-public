import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/db/database.dart';
import '../cards/cloze.dart';
import '../cards/dedupe.dart';
import '../cards/models.dart';
import 'apkg_reader.dart';
import 'csv_parser.dart';
import 'models.dart';

/// §6.3 导入编排：解析在后台 isolate，写库在主 isolate 的事务里分批完成。
class ImportService {
  ImportService(this._db);

  final AppDatabase _db;

  Future<ImportPreview> parse({
    required String fileName,
    required List<int> bytes,
    required int deckId,
  }) async {
    final extension = p.extension(fileName).toLowerCase();
    if (extension != '.apkg' && extension != '.csv') {
      throw const ApkgFailure('只支持 .apkg 与 .csv');
    }
    final parsed = await Isolate.run(
      () => extension == '.apkg' ? parseApkgBytes(bytes) : parseCsvBytes(bytes),
    );

    final existing = await existingDedupeKeys(deckId);
    final seen = <String>{...existing};
    final accepted = <ImportRow>[];
    final skipped = [...parsed.skipped];
    for (final row in parsed.accepted) {
      final key = row.dedupeKeySource;
      if (!seen.add(key)) {
        skipped.add(ImportSkip(index: row.index, reason: ImportSkipReason.duplicate));
        continue;
      }
      accepted.add(row);
    }

    return ImportPreview(
      fileName: fileName,
      format: parsed.format,
      total: parsed.total,
      accepted: accepted,
      skipped: skipped,
      warnings: parsed.warnings,
    );
  }

  Future<ImportReport> commit({
    required int deckId,
    required ImportPreview preview,
    String source = 'import',
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    var inserted = 0;
    final failed = <String>[];
    const chunkSize = 200;
    final rows = preview.accepted;

    for (var start = 0; start < rows.length; start += chunkSize) {
      final chunk = rows.skip(start).take(chunkSize).toList();
      try {
        await _db.transaction(() async {
          for (final row in chunk) {
            if (row.isCloze) {
              final template = ClozeTemplate.parse(row.clozeText);
              final noteId = await _db.into(_db.notes).insert(
                NotesCompanion.insert(
                  deckId: deckId,
                  modelType: NoteModelType.cloze.wire,
                  fieldsJson: jsonEncode({'text': row.clozeText}),
                  source: source,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
              for (final ord in template.ords) {
                await _db.into(_db.cards).insert(
                  CardsCompanion.insert(
                    noteId: noteId,
                    deckId: deckId,
                    ord: ord,
                    state: CardState.newCard.value,
                    due: now,
                  ),
                );
                inserted++;
              }
              continue;
            }
            final noteId = await _db.into(_db.notes).insert(
              NotesCompanion.insert(
                deckId: deckId,
                modelType: NoteModelType.basic.wire,
                fieldsJson: jsonEncode({'front': row.front, 'back': row.back}),
                source: source,
                createdAt: now,
                updatedAt: now,
              ),
            );
            await _db.into(_db.cards).insert(
              CardsCompanion.insert(
                noteId: noteId,
                deckId: deckId,
                ord: 0,
                state: CardState.newCard.value,
                due: now,
              ),
            );
            inserted++;
          }
        });
      } catch (e) {
        failed.add('第 ${start + 1}–${start + chunk.length} 条写入失败：$e');
      }
    }

    return ImportReport(
      inserted: inserted,
      skipped: preview.skipped.length,
      failed: failed.length,
      details: [
        '成功写入 $inserted 张',
        '跳过 ${preview.skipped.length} 张',
        if (failed.isNotEmpty) ...failed,
      ],
    );
  }

  Future<Set<String>> existingDedupeKeys(int deckId) async {
    final rows = await _db.customSelect(
      'SELECT fields_json FROM notes WHERE deck_id = ? AND deleted_at IS NULL',
      variables: [Variable.withInt(deckId)],
      readsFrom: {_db.notes},
    ).get();
    final keys = <String>{};
    for (final row in rows) {
      final fields = jsonDecode(row.read<String>('fields_json')) as Map<String, dynamic>;
      if (fields.containsKey('text')) {
        keys.add(clozeDedupeKey((fields['text'] as String?) ?? ''));
        continue;
      }
      if (fields.containsKey('question')) {
        keys.add(choiceDedupeKey(
          question: (fields['question'] as String?) ?? '',
          options: ((fields['options'] as List?) ?? const []).cast<String>(),
        ));
        continue;
      }
      keys.add(dedupeKey(
        front: (fields['front'] as String?) ?? '',
        back: (fields['back'] as String?) ?? '',
      ));
    }
    return keys;
  }
}
