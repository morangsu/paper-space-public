import 'dart:math';

/// 128 位随机同步口令：16 字节 CSPRNG 输出，编码为 32 位小写十六进制。
///
/// 只负责用系统安全的随机源生成口令；不实现任何密码算法。
String generateSyncPassphrase({Random? random}) {
  final rng = random ?? Random.secure();
  final out = StringBuffer();
  for (var i = 0; i < 16; i++) {
    out.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}
