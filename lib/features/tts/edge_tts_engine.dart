import 'package:flutter_edge_tts/flutter_edge_tts.dart';

import 'tts_engine.dart';
import 'tts_models.dart';

/// Microsoft Edge 在线朗读封装。
///
/// 它不是微软官方公开 API，只作为用户主动开启的免费在线增强；文本会发到微软。
class EdgeTtsEngine implements TtsSynthEngine {
  @override
  TtsEngineKind get kind => TtsEngineKind.edge;

  static const _defaultZhVoice = 'zh-CN-XiaoxiaoNeural';
  static const _defaultEnVoice = 'en-US-AriaNeural';

  String _defaultVoiceFor(String locale) =>
      locale.toLowerCase().startsWith('en') ? _defaultEnVoice : _defaultZhVoice;

  String _voiceFor(TtsSpeechOptions options) {
    final voice = options.voice.trim();
    return voice.isEmpty ? _defaultVoiceFor(options.locale) : voice;
  }

  String _localeForVoice(String voice, String fallback) {
    final parts = voice.split('-');
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0]}-${parts[1]}';
    }
    return fallback;
  }

  @override
  Future<TtsAudioResult> synthesize(
    String text,
    TtsSpeechOptions options,
  ) async {
    final voice = _voiceFor(options);
    final tts = FlutterEdgeTts(
      voice: voice,
      voiceLocale: _localeForVoice(voice, options.locale),
      outputFormat: EdgeTtsOutputFormat.audio24Khz96KbitrateMonoMp3,
      connectionTimeout: const Duration(seconds: 20),
    );
    try {
      final result = await tts
          .synthesize(
            text,
            prosody: EdgeTtsProsody(
              rate: options.rate.clamp(0.5, 2.0).toStringAsFixed(2),
            ),
          )
          .timeout(const Duration(seconds: 45));
      return TtsAudioResult(bytes: result.audioBytes, extension: 'mp3');
    } on EdgeTtsException catch (e) {
      throw TtsException('Edge 朗读失败：${e.message}');
    } catch (e) {
      throw TtsException('Edge 朗读失败：$e');
    } finally {
      await tts.close();
    }
  }

  @override
  Future<List<TtsVoiceOption>> listVoices(TtsSpeechOptions options) async {
    final tts = FlutterEdgeTts(
      voice: _defaultVoiceFor(options.locale),
      voiceLocale: options.locale,
    );
    try {
      final voices = await tts.getVoices().timeout(const Duration(seconds: 30));
      final locale = options.locale.trim().toLowerCase();
      final matched = locale.isEmpty
          ? voices
          : voices
                .where((v) => v.locale.toLowerCase().startsWith(locale))
                .toList(growable: false);
      final source = matched.isEmpty ? voices : matched;
      final result = source
          .where((v) => v.shortName.trim().isNotEmpty)
          .map(
            (v) => TtsVoiceOption(
              id: v.shortName,
              label: '${v.shortName} · ${v.gender} · ${v.locale}',
              locale: v.locale,
            ),
          )
          .toList(growable: false);
      result.sort((a, b) => a.label.compareTo(b.label));
      return result;
    } catch (e) {
      throw TtsException('读取 Edge 音色失败：$e');
    } finally {
      await tts.close();
    }
  }

  @override
  Future<void> dispose() async {}
}
