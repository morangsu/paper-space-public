import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/settings/settings_repository.dart';
import 'package:paper_space/features/tts/sherpa_model_manager.dart';
import 'package:paper_space/features/tts/tts_engine.dart';
import 'package:paper_space/features/tts/tts_models.dart';
import 'package:paper_space/features/tts/tts_secret_store.dart';
import 'package:paper_space/features/tts/tts_service.dart';

class _FakeEngine implements TtsSynthEngine {
  _FakeEngine(this.kind);

  @override
  final TtsEngineKind kind;
  int calls = 0;

  @override
  Future<TtsAudioResult> synthesize(
    String text,
    TtsSpeechOptions options,
  ) async {
    calls++;
    throw const TtsException('fake engine should not be called');
  }

  @override
  Future<List<TtsVoiceOption>> listVoices(TtsSpeechOptions options) async =>
      const [];

  @override
  Future<void> dispose() async {}
}

class _FakeModelManager extends SherpaModelManager {
  @override
  Future<SherpaModelStatus> status() async =>
      const SherpaModelStatus(installed: false, directory: '');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('未启用朗读 / 未同意云端时不调用任何引擎', () async {
    var settings = const AppSettings();
    final edge = _FakeEngine(TtsEngineKind.edge);
    final azure = _FakeEngine(TtsEngineKind.azure);
    final sherpa = _FakeEngine(TtsEngineKind.sherpa);
    final service = TtsService(
      settings: () => settings,
      secrets: InMemoryTtsSecretStore(),
      modelManager: _FakeModelManager(),
      edgeEngine: edge,
      azureEngine: azure,
      sherpaEngine: sherpa,
    );
    addTearDown(service.dispose);

    await expectLater(
      service.speak('你好'),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('启用朗读'),
        ),
      ),
    );
    expect(edge.calls + azure.calls + sherpa.calls, 0);

    settings = settings.copyWith(
      ttsEnabled: true,
      ttsEngine: TtsEngineKind.edge,
    );
    await expectLater(
      service.speak('你好'),
      throwsA(
        isA<TtsException>().having(
          (e) => e.message,
          'message',
          contains('Microsoft'),
        ),
      ),
    );
    expect(edge.calls + azure.calls + sherpa.calls, 0);
  });
}
