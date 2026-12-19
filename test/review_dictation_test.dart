import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/features/decks/models.dart';
import 'package:paper_space/features/review/review_input_mode.dart';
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
  Future<void> speak(String text, {double? rate}) async {
    calls.add('$text:${(rate ?? 1.0).toStringAsFixed(2)}');
    _fakeStatus = const TtsStatus(
      status: TtsPlaybackStatus.speaking,
      engine: TtsEngineKind.system,
    );
    notifyListeners();
    await Future<void>.delayed(Duration.zero);
    _fakeStatus = const TtsStatus();
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _fakeStatus = const TtsStatus();
    notifyListeners();
  }
}

Future<AppDatabase> _seedBasic() async {
  final db = AppDatabase.inMemory();
  final now = DateTime.now().toUtc().millisecondsSinceEpoch;
  final deckId = await db
      .into(db.decks)
      .insert(
        DecksCompanion.insert(
          name: '听写测试',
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
          uid: const Value('dictation-basic-1'),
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
  return db;
}

Future<AppDatabase> _seedMixed() async {
  final db = AppDatabase.inMemory();
  final now = DateTime.now().toUtc().millisecondsSinceEpoch;
  for (var d = 0; d < 2; d++) {
    final deckId = await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            name: '混合听写 $d',
            createdAt: now,
            configJson: const Value(
              '{"new_per_day":20,"review_per_day":200,"session_cap":20}',
            ),
          ),
        );
    for (var i = 0; i < 2; i++) {
      final noteId = await db
          .into(db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: 'basic',
              fieldsJson: '{"front":"混合问题 $d-$i","back":"混合答案 $d-$i"}',
              source: 'test',
              createdAt: now,
              updatedAt: now,
              uid: Value('dictation-mix-$d-$i'),
            ),
          );
      await db
          .into(db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: i,
              state: 2,
              due: now - const Duration(hours: 1).inMilliseconds,
              stability: const Value(5.0),
              difficulty: const Value(5.0),
              lastReview: Value(now - const Duration(days: 1).inMilliseconds),
            ),
          );
    }
  }
  await db
      .into(db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '1'),
      );
  return db;
}

Future<void> _setSetting(AppDatabase db, String key, String value) => db
    .into(db.appSettings)
    .insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value),
    );

Future<void> _pump(
  WidgetTester tester,
  AppDatabase db, {
  TtsService? tts,
}) async {
  tester.view.physicalSize = const Size(360, 800) * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        if (tts != null) ttsServiceProvider.overrideWithValue(tts),
      ],
      child: const PaperSpaceApp(),
    ),
  );
  await _pumpFrames(tester, 8);
}

Future<void> _pumpFrames(WidgetTester tester, [int count = 10]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('默写：从快速切换进入、输入答案核对，核对后仍由四档评分', (tester) async {
    final db = await _seedBasic();
    addTearDown(db.close);
    await _setSetting(db, 'tts_enabled', 'true');
    await _pump(tester, db);
    appRouter.go('/review');
    await _pumpFrames(tester, 12);

    await tester.tap(find.byKey(const ValueKey('mode-dictation')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('dictation-panel')), findsOneWidget);
    expect(find.text('显示答案'), findsNothing);
    expect(find.text('核对答案'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('dictation-input')),
      '  答案。 ',
    );
    await tester.tap(find.text('核对答案'));
    await tester.pumpAndSettle();

    expect(find.text('正确'), findsOneWidget);
    expect(find.byKey(const ValueKey('dictation-result')), findsOneWidget);
    expect(find.text('良好'), findsOneWidget, reason: '核对后仍要自己选四档');

    final deck = (await db.select(db.decks).get()).single;
    expect(
      DeckConfig.parse(deck.configJson).config.reviewInputMode,
      ReviewInputMode.dictation,
      reason: '快速切换只写当前科目覆盖，不改全局默认',
    );
    final settings = await DriftSettingsRepository(db).load();
    expect(settings.reviewInputMode, ReviewInputMode.normal);
  });

  testWidgets('复习页快速切换写入当前科目覆盖，可一键恢复跟随全局', (tester) async {
    final db = await _seedBasic();
    addTearDown(db.close);
    await _setSetting(db, 'tts_enabled', 'true');
    await _pump(tester, db);
    appRouter.go('/review');
    await _pumpFrames(tester, 12);

    await tester.tap(find.byKey(const ValueKey('mode-dictation')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dictation-panel')), findsOneWidget);
    var deck = (await db.select(db.decks).get()).single;
    expect(
      DeckConfig.parse(deck.configJson).config.reviewInputMode,
      ReviewInputMode.dictation,
    );

    await tester.tap(find.byKey(const ValueKey('mode-global')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dictation-panel')), findsNothing);
    expect(find.text('显示答案'), findsWidgets);
    deck = (await db.select(db.decks).get()).single;
    expect(
      DeckConfig.parse(deck.configJson).config.reviewInputMode,
      isNull,
      reason: '恢复跟随全局后清除科目覆盖',
    );
  });

  testWidgets('默写：答错时显示正确答案', (tester) async {
    final db = await _seedBasic();
    addTearDown(db.close);
    await _setSetting(db, 'review_input_mode', 'dictation');
    await _pump(tester, db);
    appRouter.go('/review');
    await _pumpFrames(tester, 12);

    await tester.enterText(
      find.byKey(const ValueKey('dictation-input')),
      '错误答案',
    );
    await tester.tap(find.text('核对答案'));
    await tester.pumpAndSettle();
    expect(find.text('答错了'), findsOneWidget);
    expect(find.text('正确答案：答案'), findsOneWidget);
  });

  testWidgets('听写：自动播放答案，支持重播与慢速', (tester) async {
    final db = await _seedBasic();
    addTearDown(db.close);
    await _setSetting(db, 'tts_enabled', 'true');
    await _setSetting(db, 'review_input_mode', 'listening');
    final fake = _FakeTtsService();
    addTearDown(fake.dispose);
    await _pump(tester, db, tts: fake);
    appRouter.go('/review');
    await _pumpFrames(tester, 12);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('dictation-panel')), findsOneWidget);
    expect(find.text('问题'), findsNothing, reason: '听写不展示题面，避免直接看答案');
    expect(find.byKey(const ValueKey('tts-speak-button')), findsNothing);
    expect(fake.calls, contains('答案:1.00'), reason: '进入卡片自动播一次');

    await tester.tap(find.byKey(const ValueKey('dictation-replay')));
    await tester.pumpAndSettle();
    expect(fake.calls.where((c) => c == '答案:1.00').length, greaterThan(1));

    await tester.tap(find.byKey(const ValueKey('dictation-slow')));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('答案:0.70'), reason: '慢速为当前语速的 70%');
  });

  testWidgets('混合复习也使用默写输入并核对', (tester) async {
    final db = await _seedMixed();
    addTearDown(db.close);
    await _setSetting(db, 'review_input_mode', 'dictation');
    await _pump(tester, db);
    appRouter.go('/review/mix');
    await _pumpFrames(tester, 14);

    expect(find.byKey(const ValueKey('dictation-panel')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('dictation-input')),
      '随便写',
    );
    await tester.tap(find.text('核对答案'));
    await tester.pumpAndSettle();
    expect(find.text('答错了'), findsOneWidget);
    expect(find.byKey(const ValueKey('dictation-result')), findsOneWidget);
  });
}
