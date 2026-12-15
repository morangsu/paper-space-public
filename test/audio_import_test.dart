import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/import/apkg_reader.dart';
import 'package:paper_space/features/import/models.dart';

/// v3.2 音频：只做「导入保留 + 播放」。
///
/// 这里测的是能在纯 Dart 里验的部分：
/// - Anki 的 `[sound:xxx]` 标记解析
/// - 音频引用的去重语义（同文字不同音频是两张卡）
/// 真实出声与四态 UI 需要真机，见 docs/V3.2-验收.md。
void main() {
  group('Anki 音频标记', () {
    test('从 [sound:xxx] 取出文件名', () {
      expect(extractSoundName('猫[sound:neko.mp3]'), 'neko.mp3');
      expect(extractSoundName('[sound:a b.ogg]'), 'a b.ogg');
      expect(extractSoundName('没有音频'), isNull);
      expect(extractSoundName('[sound:]'), isNull);
    });

    test('去掉标记后剩下要显示的文字', () {
      expect(removeSoundTags('猫[sound:neko.mp3]'), '猫');
      expect(
        removeSoundTags('a[sound:1.mp3]b[sound:2.mp3]'),
        'ab',
        reason: '多个标记全去掉',
      );
      expect(removeSoundTags('无音频'), '无音频');
    });
  });

  group('带音频的导入行', () {
    test('hasAudio 只在 ref 非空时为真', () {
      const plain = ImportRow(index: 1, front: 'a', back: 'b');
      const withAudio = ImportRow(
        index: 2,
        front: 'a',
        back: '',
        audioRef: 'media:neko.mp3',
      );
      expect(plain.hasAudio, isFalse);
      expect(withAudio.hasAudio, isTrue);
    });

    test('同文字不同音频**不是**重复（否则第二条会被丢掉）', () {
      const a = ImportRow(index: 1, front: '猫', back: '', audioRef: 'media:1.mp3');
      const b = ImportRow(index: 2, front: '猫', back: '', audioRef: 'media:2.mp3');
      const c = ImportRow(index: 3, front: '猫', back: '', audioRef: 'media:1.mp3');

      expect(a.dedupeKeySource, isNot(b.dedupeKeySource));
      expect(a.dedupeKeySource, c.dedupeKeySource, reason: '同音同文才是同一张');
    });

    test('无音频的行去重键不受影响（老行为不变）', () {
      const plain = ImportRow(index: 1, front: 'a', back: 'b');
      expect(plain.dedupeKeySource, isNot(contains('media:')));
    });
  });
}
