import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/tts/edge_tts_engine.dart';
import 'package:paper_space/features/tts/tts_engine.dart';

/// 真实 Edge 在线合成（不需要 Key，会联网把测试文本发送到 Microsoft）。
/// 默认跳过；需要时设 EDGE_TTS_LIVE=1 运行：
///   EDGE_TTS_LIVE=1 flutter test --no-pub test/edge_tts_live_test.dart
void main() {
  final enabled = Platform.environment['EDGE_TTS_LIVE'] == '1';
  test('真实 Edge 合成：应用封装返回非空 MP3', () async {
    final engine = EdgeTtsEngine();
    try {
      final result = await engine.synthesize(
        '你好，我是纸间。',
        const TtsSpeechOptions(locale: 'zh-CN'),
      );
      expect(result.extension, 'mp3');
      expect(result.bytes.length, greaterThan(1000));
    } finally {
      await engine.dispose();
    }
  }, skip: enabled ? false : '未设置 EDGE_TTS_LIVE=1，跳过真实 Edge 合成测试');
}
