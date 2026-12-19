import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// LGPL-3.0-or-later 组件的应用内声明与许可全文。
///
/// flutter_edge_tts 0.0.3 的 Edge v2 认证片段（lib/src/utils/edge_tts_utils.dart）
/// 是 rany2/edge-tts 的 LGPL-3.0-or-later 移植；其许可证全文与对应源码说明
/// 必须随应用/仓库提供，并在设置 → 关于里可离线查看。
const String edgeLgplNotice = '''
flutter_edge_tts 0.0.3（Edge 在线朗读，可选）

本应用包含 flutter_edge_tts 0.0.3 中的 Edge v2 Sec-MS-GEC 认证实现
（lib/src/utils/edge_tts_utils.dart）。该部分改编自 rany2/edge-tts，
Copyright (C) 2025 rany <rany@riseup.net>，
按 GNU Lesser General Public License v3 或更高版本（LGPL-3.0-or-later）授权。

对应源码：third_party/flutter_edge_tts/（版本 0.0.3，未修改业务代码；
pub 归档 SHA-256 542dbeebfe46009cd02d41d58435e4a22ff00e3e8b1ef8ee111b0177a49f57ed）。
上游源码：https://github.com/Moosphan/flutter_edge_tts
本应用源码：https://github.com/morangsu/paper-space-public
重建/替换说明：docs/LGPL合规复核.md
''';

bool _thirdPartyLicensesRegistered = false;

/// 构造应用内 LGPL 条目（独立出来以便测试构造内容；许可正文来自 assets）。
LicenseEntry buildEdgeLgplLicenseEntry({
  required String gpl,
  required String lgpl,
}) => LicenseEntryWithLineBreaks(
  const ['flutter_edge_tts (LGPL-3.0-or-later portion)'],
  '$edgeLgplNotice\n\nGNU GENERAL PUBLIC LICENSE v3\n$gpl\n\n'
  'GNU LESSER GENERAL PUBLIC LICENSE v3\n$lgpl',
);

/// 幂等注册；由 main() 与“关于 → 开源许可”按钮调用。
void ensureThirdPartyLicensesRegistered() {
  if (_thirdPartyLicensesRegistered) return;
  _thirdPartyLicensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    final gpl = await rootBundle.loadString('LICENSES/GPL-3.0.txt');
    final lgpl = await rootBundle.loadString('LICENSES/LGPL-3.0-or-later.txt');
    yield buildEdgeLgplLicenseEntry(gpl: gpl, lgpl: lgpl);
  });
}
