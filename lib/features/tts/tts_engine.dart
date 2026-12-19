import 'tts_models.dart';

/// 云端/离线合成引擎的最小接口。
///
/// 系统 TTS 自带播放，不走这个接口；TtsService 直接管理它。
abstract interface class TtsSynthEngine {
  TtsEngineKind get kind;

  /// 按当前设置合成一段文字；失败抛 [TtsException] 或带可读信息的异常。
  Future<TtsAudioResult> synthesize(String text, TtsSpeechOptions options);

  /// 列出可选音色；离线引擎没有可选音色时返回空列表。
  Future<List<TtsVoiceOption>> listVoices(TtsSpeechOptions options);

  Future<void> dispose();
}

/// 一次朗读的运行时参数。字段按引擎取用即可。
class TtsSpeechOptions {
  const TtsSpeechOptions({
    this.rate = 1.0,
    this.locale = 'zh-CN',
    this.voice = '',
    this.region = '',
    this.apiKey = '',
    this.speakerId = 3,
    this.modelDirectory = '',
  });

  final double rate;
  final String locale;
  final String voice;
  final String region;
  final String apiKey;
  final int speakerId;
  final String modelDirectory;
}
