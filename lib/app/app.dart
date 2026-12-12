import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/strings.dart';
import '../core/theme/tokens.dart';
import '../features/settings/settings_repository.dart';
import 'app_router.dart';

/// 屏幕字号 = 系统字号倍率 × App 内缩放，钳制在 0.85–2.0，避免极端组合把布局撑破。
double combineTextScale(double systemFactor, double appScale) {
  final safeSystem = systemFactor.isFinite && systemFactor > 0 ? systemFactor : 1.0;
  final safeApp = appScale.isFinite && appScale > 0 ? appScale : 1.0;
  return (safeSystem * safeApp).clamp(0.85, 2.0);
}

class PaperSpaceApp extends ConsumerWidget {
  const PaperSpaceApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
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
            textScaler: TextScaler.linear(combineTextScale(systemFactor, settings.fontScale)),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
