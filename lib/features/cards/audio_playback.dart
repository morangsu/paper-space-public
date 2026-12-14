import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// 卡片里的音频播放（v3.2 契约 §2.12）。
///
/// 两条硬约束：
/// 1. **同一时刻只播一条**：换到另一张卡的音频时，上一条必须自动停。
/// 2. 播放不跨页面存活：离开复习页时全部停掉，否则用户退出后还有声音。
///
/// 做法：一个进程级单例持有**唯一**的 AudioPlayer，
/// 谁要播就 claim 它；被顶掉的一方会收到 stop 回调并复位成「未播放」。
class AudioPlayback {
  AudioPlayback._();

  static final AudioPlayback instance = AudioPlayback._();

  final AudioPlayer _player = AudioPlayer();

  /// 当前持有播放器的 owner（用 widget 的 identity 区分）。
  Object? _owner;

  /// 被顶掉时通知旧 owner，让它把界面复位。
  VoidCallback? _onEvicted;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<void>? _doneSub;

  AudioPlayer get player => _player;

  bool isOwnedBy(Object owner) => identical(_owner, owner);

  /// 抢占播放器。旧 owner 会被强制停下并收到 [onEvicted]。
  ///
  /// 返回 true 表示抢到了（调用方可以继续 play）；
  /// 若同一 owner 重复调用也返回 true。
  bool claim(Object owner, {VoidCallback? onEvicted}) {
    if (identical(_owner, owner)) {
      _onEvicted = onEvicted;
      return true;
    }
    final previous = _onEvicted;
    _owner = owner;
    _onEvicted = onEvicted;
    // 先断旧订阅再停：否则 async stop 会回调到新 owner 的界面。
    _cancelSubs();
    unawaited(_player.stop());
    if (previous != null) previous();
    return true;
  }

  /// 订阅当前播放的进度/时长/结束。每次 claim 之后重新订阅。
  void listen({
    required void Function(Duration position) onPosition,
    required void Function(Duration duration) onDuration,
    required VoidCallback onComplete,
  }) {
    _cancelSubs();
    _posSub = _player.onPositionChanged.listen(onPosition);
    _durSub = _player.onDurationChanged.listen(onDuration);
    _doneSub = _player.onPlayerComplete.listen((_) => onComplete());
  }

  Future<void> playFile(File file, {Duration? from}) async {
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.play(DeviceFileSource(file.path));
    if (from != null && from > Duration.zero) {
      await _player.seek(from);
    }
  }

  Future<void> pause() => _player.pause();

  Future<void> resume() => _player.resume();

  /// 放开播放器（页面销毁时调用）。只有 owner 自己才能放开。
  Future<void> release(Object owner) async {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _onEvicted = null;
    _cancelSubs();
    await _player.stop();
  }

  void _cancelSubs() {
    _posSub?.cancel();
    _durSub?.cancel();
    _doneSub?.cancel();
    _posSub = null;
    _durSub = null;
    _doneSub = null;
  }
}
