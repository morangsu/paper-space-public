import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/features/ai/bge_embedder.dart';
import 'package:paper_space/features/ocr/ocr_engine.dart';

/// Built-in Kotlin 迁移后的原生插件冒烟：TTS 通道、ONNX 推理、RustO OCR。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Built-in Kotlin 插件冒烟：TTS / ONNX / OCR', (tester) async {
    final tts = FlutterTts();
    final languages = await tts.getLanguages;
    expect(languages, isA<List>());
    expect((languages as List), isNotEmpty, reason: '系统 TTS 应能返回语言列表');
    await tts.stop();

    final embedder = await BgeEmbedder.instance();
    final vector = await embedder.embed('插件兼容测试');
    expect(vector.length, BgeEmbedder.dimension);

    final imagePath = await _renderTextImage();
    final ocr = await OcrEngine.instance.recognize(imagePath);
    // ignore: avoid_print
    print('[BUILTIN] ocr_blocks=${ocr.blocks.map((b) => b.text).toList()}');
    expect(ocr.blocks, isNotEmpty, reason: 'RustO 应识别出测试图里的文字');
  }, timeout: const Timeout(Duration(minutes: 5)));
}

Future<String> _renderTextImage() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 600, 200),
    Paint()..color = Colors.white,
  );
  final painter = TextPainter(
    text: const TextSpan(
      text: 'HELLO 123',
      style: TextStyle(fontSize: 64, color: Colors.black),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, const Offset(40, 50));
  final image = await recorder.endRecording().toImage(600, 200);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${Directory.systemTemp.path}/builtin_kotlin_ocr.png');
  await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return file.path;
}
