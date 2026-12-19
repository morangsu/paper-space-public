import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../cards/models.dart';
import '../settings/settings_repository.dart';
import 'tts_service.dart';

/// 复习页/混合复习页共用的 TTS 自动朗读逻辑。
///
/// 只在一张卡的一面上触发一次；是否朗读由设置里的自动朗读开关决定。
mixin TtsReviewAutoRead<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String? _ttsAutoKey;
  String? _ttsAutoError;
  String? _dictationAutoKey;
  String? _dictationAutoError;
  TtsService? _ttsRef;

  TtsService get _tts {
    final cached = _ttsRef;
    if (cached != null) return cached;
    final service = ref.read(ttsServiceProvider);
    _ttsRef = service;
    return service;
  }

  /// 在 build 时缓存服务，dispose 里就不能再读 ref 了。
  void cacheTts() {
    _ttsRef ??= ref.read(ttsServiceProvider);
  }

  void resetTtsAutoRead() {
    _ttsAutoKey = null;
    _ttsAutoError = null;
    _dictationAutoKey = null;
    _dictationAutoError = null;
  }

  void stopTts() {
    final service = _ttsRef;
    if (service != null) {
      unawaited(service.stop());
      return;
    }
    if (mounted) unawaited(_tts.stop());
  }

  void maybeAutoRead(CardItem? card, bool showAnswer, AppSettings? settings) {
    if (card == null) return;
    final want =
        settings?.ttsEnabled == true &&
        (showAnswer ? settings!.ttsAutoReadBack : settings!.ttsAutoReadFront);
    if (!want) {
      _ttsAutoKey = null;
      return;
    }
    final key = '${card.id}:${showAnswer ? 'answer' : 'front'}';
    if (_ttsAutoKey == key) return;
    _ttsAutoKey = key;
    unawaited(_autoRead(card, showAnswer));
  }

  /// 听写模式下按卡片播一次；同一张卡重绘不会重复播。
  void maybeAutoReadDictation(
    CardItem card, {
    required String speechText,
    required bool enabled,
  }) {
    if (!enabled || speechText.trim().isEmpty) return;
    final key = '${card.id}:dictation';
    if (_dictationAutoKey == key) return;
    _dictationAutoKey = key;
    unawaited(_autoReadDictation(speechText));
  }

  /// 播放听写音频；[slow] 为 true 时使用当前语速的 70%（下限 0.5×）。
  Future<void> speakDictation(String text, {bool slow = false}) async {
    final settings = ref.read(settingsProvider).valueOrNull;
    final baseRate = settings?.ttsRate ?? 1.0;
    final rate = slow
        ? (baseRate * 0.7).clamp(0.5, 2.0).toDouble()
        : baseRate.clamp(0.5, 2.0).toDouble();
    await _tts.speak(text, rate: rate);
  }

  Future<void> _autoReadDictation(String speechText) async {
    try {
      await speakDictation(speechText);
      _dictationAutoError = null;
    } catch (e) {
      final message = '$e';
      if (!mounted) return;
      if (_dictationAutoError == message) return;
      _dictationAutoError = message;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('听写朗读失败：$message')));
    }
  }

  Future<void> _autoRead(CardItem card, bool answer) async {
    try {
      await _tts.speakCard(card, answer: answer);
      _ttsAutoError = null;
    } catch (e) {
      final message = '$e';
      if (!mounted) return;
      if (_ttsAutoError == message) return;
      _ttsAutoError = message;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('自动朗读失败：$message')));
    }
  }
}
