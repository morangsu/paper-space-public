import 'dart:typed_data';

/// 把 sherpa-onnx 返回的 Float32 单声道 PCM 转成 16-bit WAV。
///
/// 只做本地音频封装，不涉及任何编码/加密能力。
Uint8List float32ToPcm16Wav(Float32List samples, int sampleRate) {
  final sampleCount = samples.length;
  final dataBytes = sampleCount * 2;
  final out = ByteData(44 + dataBytes);
  void writeAscii(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      out.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  out.setUint32(4, 36 + dataBytes, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little); // PCM
  out.setUint16(22, 1, Endian.little); // mono
  out.setUint32(24, sampleRate, Endian.little);
  out.setUint32(28, sampleRate * 2, Endian.little);
  out.setUint16(32, 2, Endian.little);
  out.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  out.setUint32(40, dataBytes, Endian.little);
  for (var i = 0; i < sampleCount; i++) {
    final value = samples[i];
    final clamped = value.isNaN ? 0.0 : value.clamp(-1.0, 1.0);
    final pcm = (clamped * 32767.0).round();
    out.setInt16(44 + i * 2, pcm, Endian.little);
  }
  return out.buffer.asUint8List();
}
