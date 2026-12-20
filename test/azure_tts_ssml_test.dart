import 'package:flutter_azure_tts/flutter_azure_tts.dart';
import 'package:flutter_azure_tts/src/ssml/ssml.dart';
import 'package:flutter_test/flutter_test.dart';

Voice _voice() => Voice(
  name: 'Microsoft Server Speech Text to Speech Voice (zh-CN, XiaoxiaoNeural)',
  displayName: 'Xiaoxiao',
  localName: 'Xiaoxiao',
  shortName: 'zh-CN-XiaoxiaoNeural',
  gender: 'Female',
  locale: 'zh-CN',
  sampleRateHertz: '24000',
  voiceType: 'Neural',
  status: 'GA',
  styles: const [],
  roles: const [],
);

void main() {
  test('默认语速 1.0 不生成 prosody 标签', () {
    final ssml = Ssml(voice: _voice(), text: '你好', speed: 1.0).buildSsml;
    expect(ssml, isNot(contains('<prosody')));
    expect(ssml, contains('>你好</voice>'));
  });

  test('非 1.0 语速仍保留 prosody', () {
    final ssml = Ssml(voice: _voice(), text: '你好', speed: 1.5).buildSsml;
    expect(ssml, contains("<prosody rate='1.5'>你好</prosody>"));
  });

  test('SSML 文本转义 XML 特殊字符', () {
    final ssml = Ssml(voice: _voice(), text: 'A&B <C>', speed: 1.0).buildSsml;
    expect(ssml, contains('>A&amp;B &lt;C&gt;</voice>'));
    expect(ssml, isNot(contains('A&B')));
  });
}
