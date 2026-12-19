import 'dart:typed_data';

/// TTS 引擎类型（v3.24）。
///
/// `system` 使用系统原生 TTS；`edge`/`azure` 是用户主动开启的云端语音；
/// `sherpa` 是下载/导入模型后的本地 Kokoro 离线语音。
enum TtsEngineKind {
  system('system', '系统语音', cloud: false),
  edge('edge', 'Edge 在线', cloud: true),
  azure('azure', 'Azure 在线', cloud: true),
  sherpa('sherpa', 'Kokoro 离线', cloud: false);

  const TtsEngineKind(this.wire, this.label, {required this.cloud});

  final String wire;
  final String label;
  final bool cloud;

  static TtsEngineKind fromWire(String? wire) {
    for (final value in values) {
      if (value.wire == wire) return value;
    }
    return TtsEngineKind.system;
  }
}

enum TtsPlaybackStatus { idle, preparing, speaking, error }

/// 朗读服务对外的状态，供按钮和设置页显示。
class TtsStatus {
  const TtsStatus({
    this.status = TtsPlaybackStatus.idle,
    this.engine,
    this.message,
  });

  final TtsPlaybackStatus status;
  final TtsEngineKind? engine;
  final String? message;

  bool get busy =>
      status == TtsPlaybackStatus.preparing ||
      status == TtsPlaybackStatus.speaking;
}

/// 可选音色。`id` 对系统是 voice name，对 Edge/Azure 是 shortName。
class TtsVoiceOption {
  const TtsVoiceOption({
    required this.id,
    required this.label,
    this.locale = '',
    this.networkRequired = false,
  });

  final String id;
  final String label;
  final String locale;
  final bool networkRequired;
}

/// 云端/离线引擎合成结果。系统语音不走这里（它由系统直接播放）。
class TtsAudioResult {
  const TtsAudioResult({required this.bytes, required this.extension});

  final Uint8List bytes;
  final String extension;
}

class TtsException implements Exception {
  const TtsException(this.message);

  final String message;

  @override
  String toString() => message;
}
