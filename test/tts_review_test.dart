import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/settings/settings_repository.dart';
import 'package:paper_space/features/tts/sherpa_model_manager.dart';
import 'package:paper_space/features/tts/tts_models.dart';
import 'package:paper_space/features/tts/tts_secret_store.dart';
import 'package:paper_space/features/tts/tts_service.dart';

class _FakeTtsService extends TtsService {
  _FakeTtsService()
    : super(
        settings: () => const AppSettings(
          ttsEnabled: true,
          ttsEngine: TtsEngineKind.system,
        ),
        secrets: InMemoryTtsSecretStore(),
        modelManager: SherpaModelManager(),
      );

  final calls = <String>[];
  TtsStatus _fakeStatus = const TtsStatus();

  @override
  TtsStatus get status => _fakeStatus;

  @override
  Future<void> speakCard(CardItem card, {required bool answer}) async {
    calls.add('${card.id}:$answer');
    _fakeStatus = const TtsStatus(
      status: TtsPlaybackStatus.speaking,
      engine: TtsEngineKind.system,
    );
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _fakeStatus = const TtsStatus();
    notifyListeners();
  }
}

void main() {
  testWidgets('复习页自动朗读正面/答案，并显示朗读按钮', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deckId = await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            name: '朗读测试',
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
            fieldsJson: '{"front":"问题","back":"答案"}',
            source: 'test',
            createdAt: now,
            updatedAt: now,
            uid: const Value('tts-review-1'),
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
    Future<void> setting(String key, String value) => db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value),
        );
    await setting('current_deck_id', '$deckId');
    await setting('tts_enabled', 'true');
    await setting('tts_engine', 'system');
    await setting('tts_auto_read_front', 'true');
    await setting('tts_auto_read_back', 'true');

    final fake = _FakeTtsService();
    addTearDown(fake.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          ttsServiceProvider.overrideWithValue(fake),
        ],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.go('/review');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byKey(const ValueKey('tts-speak-button')), findsOneWidget);
    expect(fake.calls.where((c) => c.endsWith(':false')), isNotEmpty);

    final showAnswer = find.text('显示答案');
    expect(showAnswer, findsWidgets);
    await tester.tap(showAnswer.first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(fake.calls.where((c) => c.endsWith(':true')), isNotEmpty);
    expect(fake.calls, contains('stop'));
  });
}
