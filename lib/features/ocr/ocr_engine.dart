import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:rusto_flutter/rusto_flutter.dart';

import 'ocr_result.dart';

/// 本地 OCR（v3.4 契约 §2.5 / §2.16）。
///
/// 引擎：RustO（纯 Rust，MNN 推理），模型 **PP-OCRv6 small int8**——
/// det 2.6MB + rec 14MB + dict 75KB，随 App 打包，全离线。
/// 选型理由写在 docs/V3.4-选型.md（对比 flutter_paddle_ocr_v5 的
/// OpenCV 75MB 构建期下载 + 无 int8 预量化产物）。
///
/// **为什么要 Isolate**：RustO 是同步 FFI，一次小图识别在桌面约几百毫秒、
/// 手机上更久。放在主 isolate 上会让整屏掉帧，而扫描页正好有进度条要转。
class OcrEngine {
  OcrEngine._();

  static final instance = OcrEngine._();

  /// assets 里的模型三件套（small-int8）。
  static const _detAsset = 'assets/models/ocr/small-int8/det.mnn';
  static const _recAsset = 'assets/models/ocr/small-int8/rec.mnn';
  static const _dictAsset = 'assets/models/ocr/small-int8/dict.txt';

  /// 解包后的落地目录（rootBundle 里的资源是压缩包，FFI 要真实文件）。
  Future<String>? _modelDirFuture;

  Future<String> _modelDir() {
    final cached = _modelDirFuture;
    if (cached != null) return cached;
    return _modelDirFuture = _extractModels();
  }

  Future<String> _extractModels() async {
    final dir = Directory('${Directory.systemTemp.path}/paper_ocr_models');
    await dir.create(recursive: true);
    for (final entry in {
      _detAsset: 'det.mnn',
      _recAsset: 'rec.mnn',
      _dictAsset: 'dict.txt',
    }.entries) {
      final file = File('${dir.path}/${entry.value}');
      // 已经解过就不重复写：14MB 的 rec 每次启动都拷一遍没有必要，
      // 但也别只看存在——上次写一半被杀的残留会是 0 字节或截断文件。
      final expected = (await rootBundle.load(entry.key)).lengthInBytes;
      if (file.existsSync() && file.lengthSync() == expected) continue;
      final bytes = await rootBundle.load(entry.key);
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    }
    return dir.path;
  }

  /// 识别一张图。**不在主 isolate 上跑**。
  ///
  /// [isolate] 参数只给测试用：widget/单元测试里隔离 isolate 起不了 FFI，
  /// 传 false 就在当前 isolate 同步跑（测试图很小，不会卡）。
  Future<OcrResult> recognize(
    String imagePath, {
    String? modelDir,
    bool isolate = true,
  }) async {
    final dir = modelDir ?? await _modelDir();
    final started = DateTime.now();
    try {
      final blocks = await (isolate
          ? Isolate.run(() => _runSync(imagePath, dir))
          : Future.value(_runSync(imagePath, dir)));
      final ordered = OcrResult.readingOrder(blocks);
      final elapsed = DateTime.now().difference(started).inMilliseconds;
      // 耗时只落日志、不上界面：界面上多一行「识别耗时 xx ms」
      // 对复习没有帮助，但排查「为什么这次特别慢」时必须有读数。
      if (kDebugMode) {
        debugPrint('[ocr] $elapsed ms · ${ordered.length} blocks · $imagePath');
      }
      return OcrResult(
        blocks: ordered,
        outcome: OcrResult.outcomeOf(ordered),
        elapsedMs: elapsed,
      );
    } catch (e) {
      return OcrResult.failed('$e');
    }
  }

  /// 引擎本体（同步）。在 Isolate 里调用。
  static List<OcrBlock> _runSync(String imagePath, String modelDir) {
    final engine = RustO.initialize(
      jsonEncode({
        // ppv6 = PP-OCRv6 预处理/后处理配方；换模型档位也用它。
        'template': 'ppv6',
        'detection': {
          'modelPath': '$modelDir/det.mnn',
          'enabled': true,
        },
        'recognition': {
          'modelPath': '$modelDir/rec.mnn',
          'dictPath': '$modelDir/dict.txt',
          'enabled': true,
        },
      }),
    );
    try {
      final result = engine
          .detectTextBuilder()
          .image(imagePath)
          .withPostRecognition(scoreThreshold: 0.3)
          .asLines()
          .run();
      if (result is! DetectTextResultStructured) return const [];
      return [
        for (final line in result.results)
          if (line.text.trim().isNotEmpty)
            OcrBlock(
              text: line.text,
              confidence: line.score,
              left: line.frame.left.toDouble(),
              top: line.frame.top.toDouble(),
              right: line.frame.left.toDouble() + line.frame.width,
              bottom: line.frame.top.toDouble() + line.frame.height,
            ),
      ];
    } finally {
      engine.close();
    }
  }
}
