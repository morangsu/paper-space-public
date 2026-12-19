import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/review/review_input_mode.dart';
import 'package:paper_space/features/settings/settings_repository.dart';
import 'package:paper_space/features/tts/tts_models.dart';

void main() {
  late AppDatabase db;
  late DriftSettingsRepository repo;

  setUp(() {
    db = AppDatabase.inMemory();
    repo = DriftSettingsRepository(db);
  });

  tearDown(() async => db.close());

  test('TTS 设置默认关闭，引擎默认系统语音', () async {
    final loaded = await repo.load();
    expect(loaded.ttsEnabled, isFalse);
    expect(loaded.ttsEngine, TtsEngineKind.system);
    expect(loaded.ttsAutoReadFront, isFalse);
    expect(loaded.ttsAutoReadBack, isFalse);
    expect(loaded.ttsRate, 1.0);
    expect(loaded.ttsLocale, 'zh-CN');
    expect(loaded.ttsSystemVoice, '');
    expect(loaded.ttsAzureRegion, '');
    expect(loaded.ttsAzureVoice, '');
    expect(loaded.ttsSherpaSpeakerId, 3);
    expect(loaded.ttsMirrorUrl, '');
    expect(loaded.ttsCloudConsent, isFalse);
    expect(loaded.reviewInputMode, ReviewInputMode.normal);
  });

  test('TTS 设置往返，不包含 Azure Key', () async {
    await repo.save(
      const AppSettings(
        ttsEnabled: true,
        ttsEngine: TtsEngineKind.azure,
        ttsAutoReadFront: true,
        ttsAutoReadBack: true,
        ttsRate: 1.3,
        ttsLocale: 'en-US',
        ttsSystemVoice: 'some-voice',
        ttsAzureRegion: 'eastasia',
        ttsAzureVoice: 'zh-CN-XiaoxiaoNeural',
        ttsSherpaSpeakerId: 58,
        ttsMirrorUrl: 'https://example.com/model.tar.bz2',
        ttsCloudConsent: true,
        reviewInputMode: ReviewInputMode.listening,
      ),
    );
    final loaded = await repo.load();
    expect(loaded.ttsEnabled, isTrue);
    expect(loaded.ttsEngine, TtsEngineKind.azure);
    expect(loaded.ttsAutoReadFront, isTrue);
    expect(loaded.ttsAutoReadBack, isTrue);
    expect(loaded.ttsRate, 1.3);
    expect(loaded.ttsLocale, 'en-US');
    expect(loaded.ttsSystemVoice, 'some-voice');
    expect(loaded.ttsAzureRegion, 'eastasia');
    expect(loaded.ttsAzureVoice, 'zh-CN-XiaoxiaoNeural');
    expect(loaded.ttsSherpaSpeakerId, 58);
    expect(loaded.ttsMirrorUrl, 'https://example.com/model.tar.bz2');
    expect(loaded.ttsCloudConsent, isTrue);
    expect(loaded.reviewInputMode, ReviewInputMode.listening);
    final rows = await db.select(db.appSettings).get();
    expect(rows.any((row) => row.key.contains('azure_key')), isFalse);
  });

  test('已保存的旧 edge 引擎值回退到系统语音', () async {
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'tts_engine', value: 'edge'),
        );
    final loaded = await repo.load();
    expect(loaded.ttsEngine, TtsEngineKind.system);
  });

  test('损坏的语速/音色 ID/引擎回退到安全默认值', () async {
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: 'tts_engine',
            value: 'not-a-real-engine',
          ),
        );
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: 'tts_rate', value: '9.9'),
        );
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: 'tts_sherpa_speaker_id',
            value: '999',
          ),
        );
    final loaded = await repo.load();
    expect(loaded.ttsEngine, TtsEngineKind.system);
    expect(loaded.ttsRate, 2.0);
    expect(loaded.ttsSherpaSpeakerId, 102);
  });
}
