import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 发布前许可证守卫：Edge 朗读依赖内含 LGPL-3.0-or-later 片段。
/// 这里只保证许可证全文与第三方声明不丢失；是否满足 LGPL 合规仍需发布前复核。
void main() {
  test('Edge TTS 的 LGPL 许可证全文与第三方声明存在', () async {
    final license = File('LICENSES/LGPL-3.0-or-later.txt');
    expect(await license.exists(), isTrue);
    final text = await license.readAsString();
    expect(text, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(text, contains('Version 3'));
    final notices = await File('THIRD_PARTY_NOTICES.md').readAsString();
    expect(notices, contains('flutter_edge_tts'));
    expect(notices, contains('LGPL-3.0-or-later'));
    expect(notices, contains('LICENSES/LGPL-3.0-or-later.txt'));
  });
}