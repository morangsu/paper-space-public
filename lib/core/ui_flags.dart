import 'package:flutter/foundation.dart';

/// 全局 UI 开关（v2 契约 §7.11）。
///
/// 手机/平板一律走**系统返回**，各页顶部的「返回」按钮默认不显示；
/// 只有在调试时需要页内返回（例如浏览器/桌面调试、集成测试截图对比）才打开：
///
///     flutter run --dart-define=PAPER_DEBUG_BACK=true
///
/// 默认 false，release 包恒为 false。
bool showPageBackButtons =
    kDebugMode && const bool.fromEnvironment('PAPER_DEBUG_BACK');
