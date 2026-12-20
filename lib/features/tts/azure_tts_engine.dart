import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_azure_tts/flutter_azure_tts.dart';

import 'tts_engine.dart';
import 'tts_models.dart';

final RegExp _azureRegionPattern = RegExp(
  r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$',
);

/// Azure 区域名只允许字母、数字和连字符；Regi. 会拼进请求主机名，
/// 不能放行斜杠、`@`、空白等可能改变 URL 解析的字符。
bool isValidAzureRegion(String region) =>
    _azureRegionPattern.hasMatch(region.trim());

/// Microsoft Azure 官方神经语音（社区 Dart 封装，不走 Azure SDK）。
///
/// Key 与 Region 由 TtsService 传入；Key 只存 secure storage，这里只在内存中使用。
class AzureTtsEngine implements TtsSynthEngine {
  @override
  TtsEngineKind get kind => TtsEngineKind.azure;

  static const _defaultZhVoice = 'zh-CN-XiaoxiaoNeural';

  String? _initializedFor;
  List<Voice>? _voices;

  String _fingerprint(String region, String key) =>
      '$region:${sha256.convert(utf8.encode(key))}';

  Future<void> _ensureInitialized(TtsSpeechOptions options) async {
    final key = options.apiKey.trim();
    final region = options.region.trim();
    if (key.isEmpty || region.isEmpty) {
      throw const TtsException('请先在「朗读与听写」中填写并保存 Azure Key 与 Region');
    }
    if (!isValidAzureRegion(region)) {
      throw const TtsException('Azure Region 格式不对（只允许字母、数字和连字符）');
    }
    final fingerprint = _fingerprint(region, key);
    if (_initializedFor == fingerprint) return;
    try {
      FlutterAzureTts.init(
        subscriptionKey: key,
        region: region,
        withLogs: false,
      );
    } catch (e) {
      throw TtsException('Azure 初始化失败：$e');
    }
    _initializedFor = fingerprint;
    _voices = null;
  }

  Future<List<Voice>> _ensureVoices(TtsSpeechOptions options) async {
    await _ensureInitialized(options);
    final cached = _voices;
    if (cached != null) return cached;
    try {
      final response = await FlutterAzureTts.getAvailableVoices().timeout(
        const Duration(seconds: 30),
      );
      _voices = response.voices;
      return response.voices;
    } catch (e) {
      throw TtsException('读取 Azure 音色失败：$e');
    }
  }

  Future<Voice> _voiceFor(TtsSpeechOptions options, List<Voice> voices) async {
    final wanted = options.voice.trim().isEmpty
        ? _defaultZhVoice
        : options.voice.trim();
    for (final voice in voices) {
      if (voice.shortName == wanted) return voice;
    }
    final locale = options.locale.trim().toLowerCase();
    if (locale.isNotEmpty) {
      for (final voice in voices) {
        if (voice.locale.toLowerCase() == locale) return voice;
      }
    }
    throw TtsException('Azure 音色不存在：$wanted');
  }

  @override
  Future<TtsAudioResult> synthesize(
    String text,
    TtsSpeechOptions options,
  ) async {
    final voices = await _ensureVoices(options);
    final voice = await _voiceFor(options, voices);
    try {
      final params = TtsParamsBuilder()
          .voice(voice)
          .text(text)
          .audioFormat(AudioOutputFormat.audio24khz96kBitrateMonoMp3)
          .rate(options.rate.clamp(0.5, 3.0))
          .build();
      final response = await FlutterAzureTts.getTts(params)
          .timeout(const Duration(seconds: 60));
      return TtsAudioResult(bytes: response.audio, extension: 'mp3');
    } catch (e) {
      throw TtsException('Azure 朗读失败：$e');
    }
  }

  @override
  Future<List<TtsVoiceOption>> listVoices(TtsSpeechOptions options) async {
    final voices = await _ensureVoices(options);
    final locale = options.locale.trim().toLowerCase();
    final matched = locale.isEmpty
        ? voices
        : voices
              .where((v) => v.locale.toLowerCase().startsWith(locale))
              .toList(growable: false);
    final source = matched.isEmpty ? voices : matched;
    final result = source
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
  }

  @override
  Future<void> dispose() async {
    _voices = null;
    _initializedFor = null;
  }
}
