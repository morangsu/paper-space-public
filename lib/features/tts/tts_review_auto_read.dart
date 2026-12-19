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
