import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../cards/audio_playback.dart';
import '../cards/models.dart';
import '../settings/settings_repository.dart';
import 'azure_tts_engine.dart';
import 'edge_tts_engine.dart';
import 'sherpa_model_manager.dart';
import 'sherpa_tts_engine.dart';
import 'tts_audio_cache.dart';
import 'tts_engine.dart';
import 'tts_models.dart';
import 'tts_secret_store.dart';
import 'tts_text.dart';

/// 朗读总协调器：系统语音、云端合成、本地 Kokoro 都从这一个入口走。
///
/// 语音播放与卡片音频共用 [AudioPlayback] 单例：任何一方开始播放都会抢占另一方的
/// owner，旧 owner 收到 evicted 回调并复位界面，因此同一时刻只会有一种声音。
class TtsService extends ChangeNotifier {
  TtsService({
    required AppSettings Function() settings,
    required TtsSecretStore secrets,
    required SherpaModelManager modelManager,
    TtsAudioCache? cache,
    TtsSynthEngine? edgeEngine,
    TtsSynthEngine? azureEngine,
    TtsSynthEngine? sherpaEngine,
  }) : _settings = settings, // ignore: prefer_initializing_formals
       _secrets = secrets, // ignore: prefer_initializing_formals
       _modelManager = modelManager, // ignore: prefer_initializing_formals
       _cache = cache ?? TtsAudioCache(),
       _edge = edgeEngine ?? EdgeTtsEngine(),
       _azure = azureEngine ?? AzureTtsEngine(),
       _sherpa = sherpaEngine ?? SherpaTtsEngine();

  final AppSettings Function() _settings;
  final TtsSecretStore _secrets;
  final SherpaModelManager _modelManager;
  final TtsAudioCache _cache;
  final TtsSynthEngine _edge;
  final TtsSynthEngine _azure;
  final TtsSynthEngine _sherpa;

  /// 延迟到真正播放时才构造 AudioPlayer；只读设置/按钮不应提前占用原生播放器。
  late final AudioPlayback _playback = AudioPlayback.instance;

  FlutterTts? _systemTts;
  TtsStatus _status = const TtsStatus();
  int _generation = 0;
  Object? _activeOwner;
  TtsEngineKind? _activeKind;
  bool _disposed = false;

  TtsStatus get status => _status;

  TtsEngineKind? get activeEngine => _activeKind;

  Future<SherpaModelStatus> modelStatus() => _modelManager.status();

  Future<List<TtsVoiceOption>> loadVoices(TtsEngineKind kind) async {
    final s = _settings();
    switch (kind) {
      case TtsEngineKind.system:
        final tts = await _ensureSystemTts();
        final dynamic raw = await tts.getVoices;
        if (raw is! List) return const [];
        final all = <TtsVoiceOption>[];
        for (final item in raw) {
          if (item is! Map) continue;
          final name = '${item['name'] ?? ''}'.trim();
          if (name.isEmpty) continue;
          final locale = '${item['locale'] ?? ''}'.trim();
          final network = item['network_required'] == true;
          all.add(
            TtsVoiceOption(
              id: name,
              label: '$name · $locale${network ? ' · 需联网' : ' · 本机'}',
              locale: locale,
              networkRequired: network,
            ),
          );
        }
        final wanted = s.ttsLocale.trim().toLowerCase();
        final language = wanted.split('-').first;
        final matched = language.isEmpty
            ? all
            : all
                  .where(
                    (v) => v.locale
                        .toLowerCase()
                        .replaceAll('_', '-')
                        .startsWith(language),
                  )
                  .toList(growable: false);
        final source = matched.isEmpty ? all : matched;
        final unique = <String, TtsVoiceOption>{};
        for (final voice in source) {
          unique.putIfAbsent('${voice.id}|${voice.locale}', () => voice);
        }
        final result = unique.values.toList();
        result.sort((a, b) {
          if (a.networkRequired != b.networkRequired) {
            return a.networkRequired ? 1 : -1;
          }
          return a.label.compareTo(b.label);
        });
        return result;
      case TtsEngineKind.edge:
        return _edge.listVoices(TtsSpeechOptions(locale: s.ttsLocale));
      case TtsEngineKind.azure:
        final key = await _secrets.readAzureKey() ?? '';
        if (key.trim().isEmpty) {
          throw const TtsException('请先填写并保存 Azure Key');
        }
        return _azure.listVoices(
          TtsSpeechOptions(
            locale: s.ttsLocale,
            region: s.ttsAzureRegion,
            apiKey: key,
          ),
        );
      case TtsEngineKind.sherpa:
        return const [];
    }
  }

  Future<void> speakCard(CardItem card, {required bool answer}) async {
    final text = ttsTextForCard(card, answer: answer);
    await _speak(text);
  }

  /// 朗读一段文本。[rate] 为空时使用设置里的语速；听写的「慢速」会传更低的倍率。
  Future<void> speak(String text, {double? rate}) =>
      _speak(normalizeTtsText(text), rate: rate);

  Future<void> _speak(String text, {double? rate}) async {
    if (text.isEmpty) throw const TtsException('没有可朗读的文字');
    final s = _settings();
    if (!s.ttsEnabled) {
      throw const TtsException('请先在「朗读与听写」中启用朗读');
    }
    final kind = s.ttsEngine;
    if (kind.cloud && !s.ttsCloudConsent) {
      throw const TtsException('请先在「朗读与听写」中确认文本会发送到 Microsoft');
    }
    await stop();
    final generation = ++_generation;
    final effectiveRate = (rate ?? s.ttsRate).clamp(0.5, 2.0).toDouble();
    _setStatus(TtsStatus(status: TtsPlaybackStatus.preparing, engine: kind));
    try {
      switch (kind) {
        case TtsEngineKind.system:
          await _speakSystem(text, s, generation, effectiveRate);
        case TtsEngineKind.edge:
          await _speakSynthesized(
            kind,
            _edge,
            text,
            s,
            generation,
            effectiveRate,
          );
        case TtsEngineKind.azure:
          await _speakSynthesized(
            kind,
            _azure,
            text,
            s,
            generation,
            effectiveRate,
          );
        case TtsEngineKind.sherpa:
          await _speakSynthesized(
            kind,
            _sherpa,
            text,
            s,
            generation,
            effectiveRate,
          );
      }
    } catch (e) {
      if (_disposed || generation != _generation) return;
      await _releaseActive(clearStatus: false);
      if (_disposed || generation != _generation) return;
      final message = e is TtsException ? e.message : '$e';
      _setStatus(
        TtsStatus(
          status: TtsPlaybackStatus.error,
          engine: kind,
          message: message,
        ),
      );
      throw e is TtsException ? e : TtsException(message);
    }
  }

  Future<void> _speakSystem(
    String text,
    AppSettings s,
    int generation,
    double rate,
  ) async {
    final tts = await _ensureSystemTts();
    if (generation != _generation) return;
    final locale = s.ttsLocale.trim().isEmpty ? 'zh-CN' : s.ttsLocale.trim();
    final available = await tts.isLanguageAvailable(locale);
    if (available != true) {
      throw TtsException('系统没有 $locale 语音，请安装系统语音包或换用其他引擎');
    }
    await tts.setLanguage(locale);
    final voiceName = s.ttsSystemVoice.trim();
    if (voiceName.isEmpty) {
      try {
        await tts.clearVoice();
      } catch (_) {}
    } else {
      await tts.setVoice({'name': voiceName, 'locale': locale});
    }
    await tts.setSpeechRate(rate);
    await tts.setPitch(1.0);
    await tts.setVolume(1.0);
    try {
      await tts.setQueueMode(0);
    } catch (_) {
      // 非 Android 平台没有 queue mode，忽略即可。
    }
    final owner = Object();
    _activeOwner = owner;
    _activeKind = TtsEngineKind.system;
    _playback.claim(owner, onEvicted: () => _handleEvicted(owner));
    _setStatus(
      const TtsStatus(
        status: TtsPlaybackStatus.speaking,
        engine: TtsEngineKind.system,
      ),
    );
    final dynamic result = await tts.speak(text, focus: true);
    if (generation != _generation) return;
    await _releaseActive(clearStatus: false);
    if (generation != _generation) return;
    if (result != 1) {
      throw const TtsException('系统语音播放失败或被中断');
    }
    _setStatus(const TtsStatus());
  }

  Future<void> _speakSynthesized(
    TtsEngineKind kind,
    TtsSynthEngine engine,
    String text,
    AppSettings s,
    int generation,
    double rate,
  ) async {
    final options = await _optionsFor(kind, s, rate);
    final extension = kind == TtsEngineKind.sherpa ? 'wav' : 'mp3';
    final cacheKey = TtsAudioCache.keyFor(
      engine: kind.wire,
      text: text,
      voice: options.voice,
      locale: options.locale,
      rate: options.rate,
      speakerId: options.speakerId,
    );
    var file = await _cache.find(cacheKey, extension);
    if (generation != _generation) return;
    if (file == null) {
      final result = await engine.synthesize(text, options);
      if (generation != _generation) return;
      file = await _cache.write(cacheKey, result.extension, result.bytes);
      if (generation != _generation) return;
    }
    final owner = Object();
    _activeOwner = owner;
    _activeKind = kind;
    _playback.claim(owner, onEvicted: () => _handleEvicted(owner));
    _playback.listen(
      onPosition: (_) {},
      onDuration: (_) {},
      onComplete: () => _finishPlayback(owner, generation),
    );
    _setStatus(TtsStatus(status: TtsPlaybackStatus.speaking, engine: kind));
    await _playback.playFile(file);
  }

  Future<TtsSpeechOptions> _optionsFor(
    TtsEngineKind kind,
    AppSettings s,
    double rate,
  ) async {
    switch (kind) {
      case TtsEngineKind.system:
        return TtsSpeechOptions(
          rate: rate,
          locale: s.ttsLocale,
          voice: s.ttsSystemVoice,
        );
      case TtsEngineKind.edge:
        return TtsSpeechOptions(
          rate: rate,
          locale: s.ttsLocale,
          voice: s.ttsEdgeVoice,
        );
      case TtsEngineKind.azure:
        final key = await _secrets.readAzureKey() ?? '';
        return TtsSpeechOptions(
          rate: rate,
          locale: s.ttsLocale,
          voice: s.ttsAzureVoice,
          region: s.ttsAzureRegion,
          apiKey: key,
        );
      case TtsEngineKind.sherpa:
        final status = await _modelManager.status();
        if (!status.installed) {
          throw const TtsException('Kokoro 模型尚未下载或导入');
        }
        return TtsSpeechOptions(
          rate: rate,
          locale: s.ttsLocale,
          speakerId: s.ttsSherpaSpeakerId,
          modelDirectory: status.directory,
        );
    }
  }

  Future<FlutterTts> _ensureSystemTts() async {
    final existing = _systemTts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    await tts.awaitSpeakCompletion(true);
    _systemTts = tts;
    return tts;
  }

  void _finishPlayback(Object owner, int generation) {
    if (_disposed) return;
    if (!identical(_activeOwner, owner) || generation != _generation) return;
    _activeOwner = null;
    _activeKind = null;
    unawaited(_playback.release(owner));
    _setStatus(const TtsStatus());
  }

  void _handleEvicted(Object owner) {
    if (_disposed) return;
    if (!identical(_activeOwner, owner)) return;
    final kind = _activeKind;
    _activeOwner = null;
    _activeKind = null;
    _generation++;
    if (kind == TtsEngineKind.system) {
      unawaited(_systemTts?.stop() ?? Future<void>.value());
    }
    _setStatus(const TtsStatus());
  }

  Future<void> stop() async {
    if (_disposed) return;
    _generation++;
    final owner = _activeOwner;
    final kind = _activeKind;
    _activeOwner = null;
    _activeKind = null;
    if (kind == TtsEngineKind.system && _systemTts != null) {
      try {
        await _systemTts!.stop();
      } catch (_) {}
    }
    if (owner != null) {
      try {
        await _playback.release(owner);
      } catch (_) {}
    }
    if (_status.status != TtsPlaybackStatus.idle) {
      _setStatus(const TtsStatus());
    }
  }

  Future<void> _releaseActive({required bool clearStatus}) async {
    final owner = _activeOwner;
    _activeOwner = null;
    _activeKind = null;
    if (owner != null) {
      try {
        await _playback.release(owner);
      } catch (_) {}
    }
    if (clearStatus) _setStatus(const TtsStatus());
  }

  Future<void> clearCache() => _cache.clear();

  void _setStatus(TtsStatus next) {
    if (_disposed) return;
    _status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    final owner = _activeOwner;
    _activeOwner = null;
    _activeKind = null;
    if (owner != null) unawaited(_playback.release(owner));
    unawaited(_systemTts?.stop() ?? Future<void>.value());
    unawaited(_edge.dispose());
    unawaited(_azure.dispose());
    unawaited(_sherpa.dispose());
    super.dispose();
  }
}
