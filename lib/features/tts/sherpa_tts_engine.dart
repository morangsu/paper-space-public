import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'sherpa_model_manager.dart';
import 'tts_engine.dart';
import 'tts_models.dart';
import 'wav.dart';

/// 本地 Kokoro v1.1-zh（sherpa-onnx）离线引擎。
///
/// 模型在单独 isolate 中加载和推理，避免 147MB ONNX 模型阻塞 UI；
/// 模型文件由用户在设置页触发下载/导入后才存在。
class SherpaTtsEngine implements TtsSynthEngine {
  @override
  TtsEngineKind get kind => TtsEngineKind.sherpa;

  Isolate? _isolate;
  ReceivePort? _receivePort;
  StreamSubscription<dynamic>? _subscription;
  SendPort? _workerPort;
  Completer<void>? _readyCompleter;
  String? _loadedModelDirectory;
  int _nextRequestId = 0;
  final Map<int, Completer<TtsAudioResult>> _pending = {};

  @override
  Future<TtsAudioResult> synthesize(
    String text,
    TtsSpeechOptions options,
  ) async {
    final modelDirectory = options.modelDirectory.trim();
    if (modelDirectory.isEmpty) {
      throw const TtsException('Kokoro 模型尚未下载或导入');
    }
    await _ensureWorker(modelDirectory);
    final requestId = _nextRequestId++;
    final completer = Completer<TtsAudioResult>();
    _pending[requestId] = completer;
    _workerPort!.send(<Object?>[
      'generate',
      requestId,
      text,
      options.speakerId.clamp(0, 102),
      options.rate.clamp(0.5, 2.0).toDouble(),
    ]);
    return completer.future;
  }

  Future<void> _ensureWorker(String modelDirectory) async {
    if (_workerPort != null && _loadedModelDirectory == modelDirectory) {
      return;
    }
    await _disposeWorker();
    final receivePort = ReceivePort();
    _receivePort = receivePort;
    final ready = Completer<void>();
    _readyCompleter = ready;
    _subscription = receivePort.listen((dynamic message) {
      _onMessage(message);
    });
    try {
      _isolate = await Isolate.spawn<List<Object?>>(
        _sherpaWorkerMain,
        <Object?>[receivePort.sendPort, modelDirectory],
        errorsAreFatal: true,
      );
    } catch (e) {
      await _disposeWorker();
      throw TtsException('启动离线朗读失败：$e');
    }
    try {
      await ready.future.timeout(const Duration(seconds: 120));
    } on TimeoutException {
      await _disposeWorker();
      throw const TtsException('加载 Kokoro 模型超时，请重试');
    } catch (e) {
      await _disposeWorker();
      throw TtsException('加载 Kokoro 模型失败：$e');
    }
    if (_workerPort == null) {
      await _disposeWorker();
      throw const TtsException('离线朗读引擎未就绪');
    }
    _loadedModelDirectory = modelDirectory;
  }

  void _onMessage(dynamic message) {
    if (message is! List || message.isEmpty) return;
    final type = message[0];
    if (type == 'ready') {
      _workerPort = message.length > 1 ? message[1] as SendPort : null;
      final ready = _readyCompleter;
      if (ready != null && !ready.isCompleted) ready.complete();
      return;
    }
    if (type == 'init_error') {
      final error = message.length > 1 ? '${message[1]}' : '未知错误';
      final ready = _readyCompleter;
      if (ready != null && !ready.isCompleted) ready.completeError(error);
      return;
    }
    if (type == 'audio' && message.length >= 4) {
      final requestId = message[1] as int;
      final samples = message[2] as Float32List;
      final sampleRate = message[3] as int;
      final completer = _pending.remove(requestId);
      if (completer != null && !completer.isCompleted) {
        completer.complete(
          TtsAudioResult(
            bytes: float32ToPcm16Wav(samples, sampleRate),
            extension: 'wav',
          ),
        );
      }
      return;
    }
    if (type == 'error' && message.length >= 3) {
      final requestId = message[1] as int;
      final completer = _pending.remove(requestId);
      if (completer != null && !completer.isCompleted) {
        completer.completeError(TtsException('Kokoro 朗读失败：${message[2]}'));
      }
    }
  }

  @override
  Future<List<TtsVoiceOption>> listVoices(TtsSpeechOptions options) async {
    return const [];
  }

  Future<void> _disposeWorker() async {
    final worker = _workerPort;
    _workerPort = null;
    _loadedModelDirectory = null;
    final ready = _readyCompleter;
    _readyCompleter = null;
    if (ready != null && !ready.isCompleted) {
      ready.completeError('离线朗读引擎已释放');
    }
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(const TtsException('离线朗读已取消'));
      }
    }
    _pending.clear();
    if (worker != null) {
      worker.send(const <Object?>['dispose']);
    }
    await _subscription?.cancel();
    _subscription = null;
    _receivePort?.close();
    _receivePort = null;
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
    _workerPort = null;
  }

  @override
  Future<void> dispose() => _disposeWorker();
}

/// 子 isolate 入口：加载一次模型，之后接收 generate/dispose 消息。
void _sherpaWorkerMain(List<Object?> args) {
  final mainPort = args[0] as SendPort;
  final modelDirectory = args[1] as String;
  final receivePort = ReceivePort();
  try {
    sherpa.initBindings();
    final config = sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        kokoro: sherpa.OfflineTtsKokoroModelConfig(
          model: p.join(modelDirectory, kKokoroInt8ModelSpec.modelFile),
          voices: p.join(modelDirectory, kKokoroInt8ModelSpec.voicesFile),
          tokens: p.join(modelDirectory, kKokoroInt8ModelSpec.tokensFile),
          dataDir: p.join(
            modelDirectory,
            kKokoroInt8ModelSpec.espeakDataDirectory,
          ),
          lexicon: kKokoroInt8ModelSpec.lexiconFiles
              .map((name) => p.join(modelDirectory, name))
              .join(','),
        ),
        numThreads: 2,
        debug: false,
      ),
      maxNumSentences: 1,
    );
    final tts = sherpa.OfflineTts(config);
    mainPort.send(<Object?>['ready', receivePort.sendPort]);
    receivePort.listen((dynamic message) {
      if (message is! List || message.isEmpty) return;
      final command = message[0];
      if (command == 'dispose') {
        tts.free();
        receivePort.close();
        Isolate.current.kill(priority: Isolate.immediate);
        return;
      }
      if (command != 'generate' || message.length < 5) return;
      final requestId = message[1] as int;
      final text = message[2] as String;
      final speakerId = message[3] as int;
      final speed = message[4] as double;
      try {
        final audio = tts.generate(text: text, sid: speakerId, speed: speed);
        mainPort.send(<Object?>[
          'audio',
          requestId,
          audio.samples,
          audio.sampleRate,
        ]);
      } catch (e) {
        mainPort.send(<Object?>['error', requestId, '$e']);
      }
    });
  } catch (e) {
    mainPort.send(<Object?>['init_error', '$e']);
    receivePort.close();
  }
}
