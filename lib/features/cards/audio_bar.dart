import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/tokens.dart';
import 'audio_playback.dart';
import 'media_store.dart';

/// 卡片内联的音频播放条（v3.2 契约 §2.12）。
///
/// 契约要求的四态：未播放 / 播放中 / 已播完 / 加载失败。
/// 位置固定：题干下方，卡内内联，不弹独立播放器。
///
/// 同时多条只播一条：靠 [AudioPlayback] 的 claim/evict 保证——
/// 这条被别的卡顶掉时会自动复位成「未播放」。
class AudioBar extends StatefulWidget {
  const AudioBar({
    super.key,
    required this.value,
    required this.store,
    required this.semanticsLabel,
    this.autoPlay = false,
  });

  /// `media:<name>` 引用。
  final String value;
  final MediaStore store;

  /// 契约 §2.12：读屏要报「播放/暂停 + 时长」。
  final String semanticsLabel;

  /// 进入即自动播放（契约 §2.12：默认关，设置里可开）。
  ///
  /// 只在复习页的正面传 true；详情页/卡库永远不自动出声。
  final bool autoPlay;

  @override
  State<AudioBar> createState() => _AudioBarState();
}

enum _AudioState { idle, playing, finished, failed }

class _AudioBarState extends State<AudioBar> {
  _AudioState _state = _AudioState.idle;
  File? _file;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(AudioBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _resolve();
  }

  /// 只有真的播放过才去碰播放器单例。
  ///
  /// 没播过还去 release 会在 widget 测试里把 AudioPlayer 构造出来
  /// （要平台通道），测试直接挂住。
  bool _claimed = false;

  @override
  void dispose() {
    // 页面/卡片销毁时放开播放器：否则退出复习页后声音还在。
    if (_claimed) {
      unawaited(AudioPlayback.instance.release(this));
    }
    super.dispose();
  }

  Future<void> _resolve() async {
    final file = await widget.store.resolve(widget.value);
    if (!mounted) return;
    setState(() {
      _file = file;
      // 解析不到就是「加载失败」——契约要求有这个态，且不能崩。
      _state = file == null ? _AudioState.failed : _AudioState.idle;
    });
    // 自动播放只在文件真的存在时触发；失败态不自动重试，免得循环。
    if (widget.autoPlay && file != null) {
      await _toggle();
    }
  }

  Future<void> _toggle() async {
    final file = _file;
    if (file == null) {
      // 失败态点一下 = 重试。
      setState(() => _state = _AudioState.idle);
      await _resolve();
      return;
    }
    final playback = AudioPlayback.instance;
    try {
      if (_state == _AudioState.playing) {
        await playback.pause();
        if (!mounted) return;
        setState(() => _state = _AudioState.idle);
        return;
      }
      // 抢播放器：别的卡正在播会被强制停掉。
      _claimed = true;
      playback.claim(
        this,
        onEvicted: () {
          if (!mounted) return;
          setState(() {
            _state = _AudioState.idle;
            _position = Duration.zero;
          });
        },
      );
      playback.listen(
        onPosition: (position) {
          if (!mounted) return;
          setState(() => _position = position);
        },
        onDuration: (duration) {
          if (!mounted) return;
          setState(() => _duration = duration);
        },
        onComplete: () {
          if (!mounted) return;
          setState(() {
            _state = _AudioState.finished;
            _position = _duration;
          });
        },
      );
      // 已播完再点 = 从头来。
      await playback.playFile(
        file,
        from: _state == _AudioState.finished ? Duration.zero : _position,
      );
      if (!mounted) return;
      setState(() => _state = _AudioState.playing);
    } catch (e) {
      if (!mounted) return;
      setState(() => _state = _AudioState.failed);
    }
  }

  static String _fmt(Duration d) {
    final total = d.inSeconds;
    final m = (total ~/ 60).toString();
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final failed = _state == _AudioState.failed;
    final playing = _state == _AudioState.playing;
    final finished = _state == _AudioState.finished;

    final played = _duration.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0);

    // 契约 §2.12：读屏要报「播放/暂停 + 时长」。
    final semantics = failed
        ? '${widget.semanticsLabel}，加载失败'
        : playing
            ? '${widget.semanticsLabel}，暂停，时长 ${_fmt(_duration)}'
            : '${widget.semanticsLabel}，播放，时长 ${_fmt(_duration)}';

    return Semantics(
      label: semantics,
      button: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: t.colors.surface2,
          borderRadius: BorderRadius.circular(t.radii.md),
          border: Border.all(
            color: failed ? t.colors.danger.withValues(alpha: 0.5) : t.colors.border,
          ),
        ),
        child: Row(
          children: [
            // 圆形播放键：播放 / 暂停 / 重播 / 重试。
            InkWell(
              onTap: _toggle,
              customBorder: const CircleBorder(),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: failed
                      ? t.colors.danger.withValues(alpha: 0.12)
                      : t.colors.accentSoft,
                ),
                child: Icon(
                  failed
                      ? Icons.error_outline
                      : playing
                          ? Icons.pause
                          : finished
                              ? Icons.replay
                              : Icons.play_arrow,
                  size: 20,
                  color: failed ? t.colors.danger : t.colors.accentStrong,
                ),
              ),
            ),
            const SizedBox(width: 12),
            // 进度轨 + 时间。
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: failed ? 0 : played,
                      minHeight: 4,
                      backgroundColor: t.colors.border,
                      valueColor: AlwaysStoppedAnimation(
                        failed ? t.colors.danger : t.colors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    failed
                        ? '音频加载失败 · 点击重试'
                        : '${_fmt(_position)} / ${_fmt(_duration)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: failed ? t.colors.danger : t.colors.hint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
