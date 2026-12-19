import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 真机 UI 冒烟：复习页切到默写，输入答案核对后出现四档评分。
/// 运行：`flutter test integration_test/dictation_ui_test.dart -d <deviceId>`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('真机：默写模式输入答案并核对', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deckId = await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            name: '默写真机',
            createdAt: now,
            configJson: const Value(
              '{"new_per_day":20,"review_per_day":200,"session_cap":20}',
            ),
          ),
        );
    final noteId = await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: jsonEncode({'front': '默写真机题面', 'back': '默写真机答案'}),
            source: 'integration',
            createdAt: now,
            updatedAt: now,
            uid: const Value('dictation-ui-1'),
          ),
        );
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 0,
            due: now,
          ),
        );
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'),
        );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    appRouter.go('/review');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    await tester.tap(find.byKey(const ValueKey('mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-mode-dictation')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('dictation-panel')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('dictation-input')),
      '默写真机答案',
    );
    await tester.tap(find.text('核对答案'));
    await tester.pumpAndSettle();
    expect(find.text('正确'), findsOneWidget);
    expect(find.text('良好'), findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
