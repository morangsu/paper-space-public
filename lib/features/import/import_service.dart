import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/db/database.dart';
import '../cards/cloze.dart';
import '../cards/dedupe.dart';
import '../cards/media_store.dart';
import '../cards/models.dart';
import '../cards/templates.dart';
import 'apkg_reader.dart';
import 'csv_parser.dart';
import 'markdown_parser.dart';
import 'models.dart';

/// §6.3 导入编排：解析在后台 isolate，写库在主 isolate 的事务里分批完成。
class ImportService {
  ImportService(this._db, {this.media});

  final AppDatabase _db;

  /// v3.2：apkg 里解出来的音频要落盘，才有 `media:<name>` 可引用。
  final MediaStore? media;

  /// fields_json 里存模板快照的键（与 card_repository_impl 的 `_templateKey` 一致）。
  static const _templateKey = '_template';

  /// 音频卡用的模板快照（v3.2 契约 §2.12：音频字段「只在导入时自动带」）。
  static const audioTemplate = CardTemplate(
    id: 0,
    name: '文字 + 音频',
    builtin: false,
    fields: [
      TemplateField(key: 'front', label: '正面'),
      TemplateField(key: 'audio', label: '音频', type: FieldType.audio),
    ],
  );

  /// 把解析产物里的音频写进私有目录，返回文件名 -> 引用。
  Future<Map<String, String>> _persistAudio(
    Map<String, List<int>> audio,
  ) async {
    final store = media;
    if (store == null || audio.isEmpty) return const {};
    final refs = <String, String>{};
    for (final entry in audio.entries) {
      if (entry.value.isEmpty) continue;
      await store.writeNamed(entry.key, entry.value);
      refs[entry.key] = MediaStore.scheme + entry.key;
    }
    return refs;
  }

  Future<ImportPreview> parse({
    required String fileName,
    required List<int> bytes,
    required int deckId,
  }) async {
    final extension = p.extension(fileName).toLowerCase();
    if (extension != '.apkg' &&
        extension != '.csv' &&
        extension != '.md' &&
        extension != '.markdown') {
      throw const ApkgFailure('只支持 .apkg、.csv 与 .md/.markdown');
    }
    final parsed = await Isolate.run(() {
      if (extension == '.apkg') return parseApkgBytes(bytes);
      if (extension == '.csv') return parseCsvBytes(bytes);
      return parseMarkdownBytes(bytes);
    });

    // 音频先落盘再算去重键：去重键里带的是 `media:<name>`，
    // 名字落定之后两条卡才算得出一致的键。
    final audioRefs = await _persistAudio(parsed.audio);

    final existing = await existingDedupeKeys(deckId);
    final seen = <String>{...existing};
    final accepted = <ImportRow>[];
    final skipped = [...parsed.skipped];
    for (final raw in parsed.accepted) {
      final row = raw.hasAudio && audioRefs.containsKey(raw.audioRef)
          ? ImportRow(
              index: raw.index,
              front: raw.front,
              back: raw.back,
              clozeText: raw.clozeText,
              audioRef: audioRefs[raw.audioRef]!,
            )
          : raw;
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
            // v3.2：带音频的行写成「文字 + 音频」自定义模板卡。
            // 音频字段只有导入时才自动带（契约 §2.12），所以这里内联建模板快照。
            final fields = row.hasAudio
                ? <String, String>{
                    'front': row.front,
                    'audio': row.audioRef,
                  }
                : <String, String>{'front': row.front, 'back': row.back};
            final noteId = await _db.into(_db.notes).insert(
              NotesCompanion.insert(
                deckId: deckId,
                modelType: row.hasAudio
                    ? NoteModelType.custom.wire
                    : NoteModelType.basic.wire,
                fieldsJson: jsonEncode(
                  row.hasAudio
                      ? {
                          ...fields,
                          _templateKey: audioTemplate.toJson(),
                        }
                      : fields,
                ),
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
