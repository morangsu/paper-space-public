import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/features/tts/tts_audio_cache.dart';
import 'package:paper_space/features/tts/wav.dart';

void main() {
  test('缓存键包含引擎、文本、音色、语速和音色 ID', () {
    String key({
      String engine = 'edge',
      String text = '你好',
      String voice = 'zh-CN-XiaoxiaoNeural',
      String locale = 'zh-CN',
      double rate = 1.0,
      int speaker = 3,
    }) => TtsAudioCache.keyFor(
      engine: engine,
      text: text,
      voice: voice,
      locale: locale,
      rate: rate,
      speakerId: speaker,
    );

    final base = key();
    expect(key(), base);
    expect(key(engine: 'azure'), isNot(base));
    expect(key(text: '再见'), isNot(base));
    expect(key(voice: 'en-US-AriaNeural'), isNot(base));
    expect(key(rate: 1.2), isNot(base));
    expect(key(speaker: 58), isNot(base));
  });

  test('缓存写入、命中、清除', () async {
    final tmp = await Directory.systemTemp.createTemp('tts_cache');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });
    final cache = TtsAudioCache(baseDirectory: () async => tmp);
    expect(await cache.find('abc', 'mp3'), isNull);
    final bytes = Uint8List.fromList(utf8.encode('fake audio'));
    final file = await cache.write('abc', 'mp3', bytes);
    expect(await file.exists(), isTrue);
    final found = await cache.find('abc', 'mp3');
    expect(found, isNotNull);
    expect(await found!.readAsBytes(), bytes);
    await cache.clear();
    expect(await cache.find('abc', 'mp3'), isNull);
  });

  test('缓存超过上限时删除最旧文件且保留刚写入的文件', () async {
    final tmp = await Directory.systemTemp.createTemp('tts_cache_cap');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });
    final cache = TtsAudioCache(baseDirectory: () async => tmp, maxBytes: 40);
    final old = await cache.write(
      'old',
      'mp3',
      Uint8List.fromList(List<int>.filled(20, 1)),
    );
    await old.setLastModified(
      DateTime.now().subtract(const Duration(hours: 2)),
    );
    final mid = await cache.write(
      'mid',
      'mp3',
      Uint8List.fromList(List<int>.filled(20, 2)),
    );
    await mid.setLastModified(
      DateTime.now().subtract(const Duration(hours: 1)),
    );
    final latest = await cache.write(
      'latest',
      'mp3',
      Uint8List.fromList(List<int>.filled(20, 3)),
    );
    expect(await latest.exists(), isTrue);
    expect(await cache.find('latest', 'mp3'), isNotNull);
    expect(await cache.find('old', 'mp3'), isNull);
    expect(await cache.find('mid', 'mp3'), isNotNull);
    expect(
      await tmp.list(recursive: true).where((e) => e is File).toList(),
      hasLength(2),
    );
  });

  test('Float32 PCM 转 WAV 头正确', () {
    final samples = Float32List.fromList([0.0, 1.0, -1.0]);
    final wav = float32ToPcm16Wav(samples, 24000);
    expect(wav.length, 44 + 6);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
    final data = ByteData.sublistView(wav);
    expect(data.getUint32(24, Endian.little), 24000);
    expect(data.getUint16(34, Endian.little), 16);
    expect(data.getInt16(44, Endian.little), 0);
    expect(data.getInt16(46, Endian.little), 32767);
    expect(data.getInt16(48, Endian.little), -32767);
  });
}
