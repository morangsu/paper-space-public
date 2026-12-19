import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/license_notices.dart';

/// LGPL-3.0-or-later 工程合规守卫。
/// 只验证材料与接线存在；法律意见/发布 tag 绑定仍见 docs/LGPL合规复核.md。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GPLv3/LGPLv3 官方全文与版权声明存在于仓库', () async {
    final gpl = await File('LICENSES/GPL-3.0.txt').readAsString();
    final lgpl = await File('LICENSES/LGPL-3.0-or-later.txt').readAsString();
    expect(gpl.trimLeft(), startsWith('GNU GENERAL PUBLIC LICENSE'));
    expect(lgpl.trimLeft(), startsWith('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(lgpl, isNot(startsWith('+')));
    expect(lgpl, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(gpl, contains('GNU GENERAL PUBLIC LICENSE'));
    final notices = await File('THIRD_PARTY_NOTICES.md').readAsString();
    expect(notices, contains('Copyright (C) 2025 rany'));
    expect(notices, contains('third_party/flutter_edge_tts'));
    expect(notices, contains('LICENSES/GPL-3.0.txt'));
    expect(notices, contains('docs/LGPL合规复核.md'));
  });

  test('LGPL 对应源码已 vendored 且由构建直接使用', () async {
    final pubspec = (await File(
      'pubspec.yaml',
    ).readAsString()).replaceAll('\r\n', '\n');
    expect(
      pubspec,
      contains('flutter_edge_tts:\n    path: third_party/flutter_edge_tts'),
    );
    expect(pubspec, contains('- LICENSES/GPL-3.0.txt'));
    expect(pubspec, contains('- LICENSES/LGPL-3.0-or-later.txt'));
    final lock = await File('pubspec.lock').readAsString();
    expect(lock, contains('path: "third_party/flutter_edge_tts"'));
    final source = File(
      'third_party/flutter_edge_tts/lib/src/utils/edge_tts_utils.dart',
    );
    expect(await source.exists(), isTrue);
    final code = await source.readAsString();
    expect(code, contains('SPDX-License-Identifier: LGPL-3.0-or-later'));
    expect(code, contains('Copyright (C) 2025 rany'));
    expect(await File('third_party/flutter_edge_tts/NOTICE').exists(), isTrue);
    expect(await File('third_party/flutter_edge_tts/LICENSE').exists(), isTrue);
    expect(await File('docs/LGPL合规复核.md').exists(), isTrue);
    final appNotice = await File('lib/core/license_notices.dart')
        .readAsString();
    expect(appNotice, contains('LICENSES/GPL-3.0.txt'));
    expect(appNotice, contains('LICENSES/LGPL-3.0-or-later.txt'));
    expect(appNotice, contains('Copyright (C) 2025 rany'));
  });

  test('应用内 LGPL 条目与 assets 许可全文包含版权、源码与 GPL/LGPL', () async {
    final gpl = await rootBundle.loadString('LICENSES/GPL-3.0.txt');
    final lgpl = await rootBundle.loadString('LICENSES/LGPL-3.0-or-later.txt');
    final entry = buildEdgeLgplLicenseEntry(gpl: gpl, lgpl: lgpl);
    expect(
      entry.packages,
      contains('flutter_edge_tts (LGPL-3.0-or-later portion)'),
    );
    final text = entry.paragraphs.map((paragraph) => paragraph.text).join('\n');
    expect(text, contains('Copyright (C) 2025 rany'));
    expect(text, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(text, contains('GNU GENERAL PUBLIC LICENSE'));
    expect(text, contains('third_party/flutter_edge_tts'));
    expect(text, contains('docs/LGPL合规复核.md'));
  });
}
