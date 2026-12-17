import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/strings.dart';
import '../core/theme/tokens.dart';
import '../features/settings/settings_repository.dart';
import 'app_intent_bridge.dart';
import '../core/app_intents.dart';
import 'app_router.dart';

/// 屏幕字号 = 系统字号倍率 × App 内缩放，钳制在 0.85–2.0，避免极端组合把布局撑破。
double combineTextScale(double systemFactor, double appScale) {
  final safeSystem = systemFactor.isFinite && systemFactor > 0
      ? systemFactor
      : 1.0;
  final safeApp = appScale.isFinite && appScale > 0 ? appScale : 1.0;
  return (safeSystem * safeApp).clamp(0.85, 2.0);
}

class PaperSpaceApp extends ConsumerWidget {
  const PaperSpaceApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.valueOrNull;

    // 设置还没读出来时**先不建 router**：
    //   - 冷启动时「打开 SQLite → 读 app_settings」是 Dart 侧唯一的大开销（实测 ~102ms）
    //   - 但路由的首屏落在哪（引导门 / 启动页偏好）要等设置，不能提前猜
    // 所以这一帧只画与启动图**同色**的空底，用户看到的是连续的米色，
    // 而不是白闪；设置一到立刻换成真正的 router。
    if (settings == null) {
      final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
      // **加载失败必须说出来**：以前这里只看 valueOrNull，把「还在读」和
      // 「读挂了」混成一件事，结果数据库迁移失败时用户只看到一片永久纯色，
      // 既没有转圈也没有错误信息，只能强杀重开。真机上踩到过。
      if (settingsAsync.hasError) {
        return _SettingsFailedView(
          error: settingsAsync.error,
          dark: dark,
          onRetry: () => ref.invalidate(settingsProvider),
        );
      }
      return ColoredBox(
        color: dark ? paperDark.bg : paperLight.bg,
        child: const SizedBox.expand(),
      );
    }

    final brightness = switch (settings.themeMode) {
      AppThemeMode.light => Brightness.light,
      AppThemeMode.dark => Brightness.dark,
      AppThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    final colors = brightness == Brightness.dark ? paperDark : paperLight;

    return MaterialApp.router(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      theme: buildPaperTheme(c: colors, brightness: brightness),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        // 系统字号（无障碍设置）与 App 内「字号缩放」相乘，而不是互相覆盖：
        // 之前只取 App 值，系统放大字体会被无声忽略（真机 1.3 倍时文字没变）。
        final systemFactor = MediaQuery.textScalerOf(context).scale(16) / 16;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              combineTextScale(systemFactor, settings.fontScale),
            ),
          ),
          child: AppIntentBridge(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}

/// 设置读取失败时的兜底页。
///
/// 以前这种情况只剩一片纯色（同色占位），用户既不知道出了什么事，也没法自救。
/// 这里给出：发生了什么、可能的原因、以及一个「重试」。
class _SettingsFailedView extends StatelessWidget {
  const _SettingsFailedView({
    required this.error,
    required this.dark,
    required this.onRetry,
  });

  final Object? error;
  final bool dark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = dark ? paperDark : paperLight;
    // 这个页面渲染在 MaterialApp **之外**（settings 还没就绪，router 都没建），
    // 所以没有任何祖先提供 Directionality / Material：
    // 少了前者 Icon 直接抛「No Directionality widget found」，
    // 少了后者 FilledButton 会找不到 Material 祖先。
    // 真机上这两个都会把兜底页本身变成红色错误屏——兜底页自己先崩了，很荒唐。
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: c.bg,
        child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sd_card_alert_outlined, size: 40, color: c.danger),
              const SizedBox(height: 14),
              Text(
                '本机数据打不开',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '读设置这一步失败了，通常是数据库版本或文件损坏。'
                '你的卡片还在本机，没有丢。'
                '若重试无效，可到 设置 · 数据与隐私 从备份恢复。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.7, color: c.hint),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('重试')),
              const SizedBox(height: 12),
              Text(
                '$error',
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: c.text3),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
