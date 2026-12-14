import 'package:material_ui/material_ui.dart';

/// 设计令牌：数值逐条来自 design/prototypes/v1/index.html 的 :root 与 [data-theme="dark"]。
@immutable
class PaperColors {
  const PaperColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.rail,
    required this.text,
    required this.text2,
    required this.text3,
    required this.hint,
    required this.border,
    required this.borderStrong,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.accent2,
    required this.success,
    required this.warning,
    required this.danger,
    required this.progress,
    required this.onAccent,
    required this.cardLine,
    required this.gridLine,
    required this.glass,
    required this.glassBorder,
    required this.accentGradientStart,
    required this.accentGradientEnd,
    required this.heat,
    required this.heatCellBorder,
    required this.bubbleUserBg,
    required this.bubbleUserFg,
    required this.bubbleAiBg,
    required this.bubbleAiBorder,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color rail;
  final Color text;
  final Color text2;
  final Color text3;
  final Color hint;
  final Color border;
  final Color borderStrong;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color accent2;
  final Color success;
  final Color warning;
  final Color danger;
  final Color progress;
  final Color onAccent;
  final Color cardLine;
  final Color gridLine;
  final Color glass;
  final Color glassBorder;
  final Color accentGradientStart;
  final Color accentGradientEnd;

  /// 热力图 5 档色阶（v2 新增，索引 0–4；heat[1] 同时被四档评分的「良好」复用）。
  final List<Color> heat;

  /// 热力格描边。
  final Color heatCellBorder;

  /// AI 对话气泡（v2 新增）。
  final Color bubbleUserBg;
  final Color bubbleUserFg;
  final Color bubbleAiBg;
  final Color bubbleAiBorder;

  static Color _lerp(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  List<Color> _lerpHeat(List<Color> o, double t) => [
    for (var i = 0; i < heat.length && i < o.length; i++)
      _lerp(heat[i], o[i], t),
  ];

  PaperColors lerpTo(PaperColors o, double t) => PaperColors(
    bg: _lerp(bg, o.bg, t),
    surface: _lerp(surface, o.surface, t),
    surface2: _lerp(surface2, o.surface2, t),
    surface3: _lerp(surface3, o.surface3, t),
    rail: _lerp(rail, o.rail, t),
    text: _lerp(text, o.text, t),
    text2: _lerp(text2, o.text2, t),
    text3: _lerp(text3, o.text3, t),
    hint: _lerp(hint, o.hint, t),
    border: _lerp(border, o.border, t),
    borderStrong: _lerp(borderStrong, o.borderStrong, t),
    accent: _lerp(accent, o.accent, t),
    accentStrong: _lerp(accentStrong, o.accentStrong, t),
    accentSoft: _lerp(accentSoft, o.accentSoft, t),
    accent2: _lerp(accent2, o.accent2, t),
    success: _lerp(success, o.success, t),
    warning: _lerp(warning, o.warning, t),
    danger: _lerp(danger, o.danger, t),
    progress: _lerp(progress, o.progress, t),
    onAccent: _lerp(onAccent, o.onAccent, t),
    cardLine: _lerp(cardLine, o.cardLine, t),
    gridLine: _lerp(gridLine, o.gridLine, t),
    glass: _lerp(glass, o.glass, t),
    glassBorder: _lerp(glassBorder, o.glassBorder, t),
    accentGradientStart: _lerp(accentGradientStart, o.accentGradientStart, t),
    accentGradientEnd: _lerp(accentGradientEnd, o.accentGradientEnd, t),
    heat: _lerpHeat(o.heat, t),
    heatCellBorder: _lerp(heatCellBorder, o.heatCellBorder, t),
    bubbleUserBg: _lerp(bubbleUserBg, o.bubbleUserBg, t),
    bubbleUserFg: _lerp(bubbleUserFg, o.bubbleUserFg, t),
    bubbleAiBg: _lerp(bubbleAiBg, o.bubbleAiBg, t),
    bubbleAiBorder: _lerp(bubbleAiBorder, o.bubbleAiBorder, t),
  );
}

const paperLight = PaperColors(
  bg: Color(0xFFEAE5DB),
  surface: Color(0xFFFFFCF6),
  surface2: Color(0xFFF3EEE4),
  surface3: Color(0xFFDFD8CB),
  rail: Color(0xFFE4DFD3),
  text: Color(0xFF332D2A),
  text2: Color(0xFF5C5149),
  text3: Color(0xFF7A7069),
  hint: Color(0xFF857B72),
  border: Color(0xFFEDE4D9),
  borderStrong: Color(0xFFDBCFBF),
  accent: Color(0xFFFF7F50),
  accentStrong: Color(0xFFB4520F),
  accentSoft: Color(0xFFFFF0E6),
  accent2: Color(0xFFFFA07A),
  success: Color(0xFF2E7D5B),
  warning: Color(0xFF8A560A),
  danger: Color(0xFFB63A27),
  progress: Color(0x2EFF7F50),
  onAccent: Color(0xFF2B1B12),
  cardLine: Color(0x0B000000),
  gridLine: Color(0x0F784828),
  glass: Color(0xA8FFFDFC),
  glassBorder: Color(0xCCFFFFFF),
  accentGradientStart: Color(0xFFFFA07A),
  accentGradientEnd: Color(0xFFFF7F50),
  heat: [
    Color(0xFFF1ECE2),
    Color(0xFFFFE3D3),
    Color(0xFFFFB089),
    Color(0xFFF07A45),
    Color(0xFFB5451C),
  ],
  heatCellBorder: Color(0x0F8B5A2B),
  bubbleUserBg: Color(0xFFFFF0E6),
  bubbleUserFg: Color(0xFFB4520F),
  bubbleAiBg: Color(0xFFFFFCF6),
  bubbleAiBorder: Color(0x298B5A2B),
);

const paperDark = PaperColors(
  bg: Color(0xFF1A1817),
  surface: Color(0xFF252321),
  surface2: Color(0xFF2A2825),
  surface3: Color(0xFF322F2B),
  rail: Color(0xFF141312),
  text: Color(0xFFE5DED5),
  text2: Color(0xFFC9C0B6),
  text3: Color(0xFF998F88),
  hint: Color(0xFF998F88),
  border: Color(0xFF3A332E),
  borderStrong: Color(0xFF4B423B),
  accent: Color(0xFFFF8A5C),
  accentStrong: Color(0xFFFFB08A),
  accentSoft: Color(0xFF3A2419),
  accent2: Color(0xFFE8825F),
  success: Color(0xFF4DB08A),
  warning: Color(0xFFE0A94A),
  danger: Color(0xFFF07A66),
  progress: Color(0xFF3D332D),
  onAccent: Color(0xFF1A1817),
  cardLine: Color(0xFF3A332E),
  gridLine: Color(0x09FFFFFF),
  glass: Color(0x9E262220),
  glassBorder: Color(0x14FFFFFF),
  accentGradientStart: Color(0xFFE8825F),
  accentGradientEnd: Color(0xFFD9653B),
  heat: [
    Color(0xFF2A2724),
    Color(0xFF3E2A20),
    Color(0xFF6B3A22),
    Color(0xFFA4522A),
    Color(0xFFD07846),
  ],
  heatCellBorder: Color(0x0DFFFFFF),
  bubbleUserBg: Color(0xFF3A2419),
  bubbleUserFg: Color(0xFFFFB08A),
  bubbleAiBg: Color(0xFF26231F),
  bubbleAiBorder: Color(0x12FFFFFF),
);

const paperRadii = PaperRadii(sm: 10, md: 14, lg: 20, xl: 28, review: 12);

@immutable
class PaperRadii {
  const PaperRadii({
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.review,
  });

  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double review;

  PaperRadii lerpTo(PaperRadii o, double t) => PaperRadii(
    sm: sm + (o.sm - sm) * t,
    md: md + (o.md - md) * t,
    lg: lg + (o.lg - lg) * t,
    xl: xl + (o.xl - xl) * t,
    review: review + (o.review - review) * t,
  );
}

/// 通过 `Theme.of(context).extension<PaperTheme>()` 取令牌。
@immutable
class PaperTheme extends ThemeExtension<PaperTheme> {
  const PaperTheme({required this.colors, required this.radii});

  final PaperColors colors;
  final PaperRadii radii;

  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [colors.accentGradientStart, colors.accentGradientEnd],
  );

  /// 卡片投影。`blurRadius` 是高斯核的 sigma，成本随它增长得很快，
  /// 而这里 alpha 只有 4%–7%——是「用最贵的模糊画最淡的影」。
  ///
  /// v3.7 实测（见 docs/V3.7-掉帧优化.md）：
  /// 真机上滚动时 raster p50 一度是 **16.06ms**，正好顶着一帧预算 16.67ms。
  /// 但**没有靠调小半径来修**——那会改变视觉。修法是让卡片自带
  /// `RepaintBoundary`（`PaperCard` 里），滚动时复用光栅结果，
  /// 半径 30/40 原样保留，raster 落到 **4.2ms**、滚动段 0% 掉帧。
  List<BoxShadow> get shadow1 => const [
    BoxShadow(color: Color(0x0A000000), blurRadius: 30, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x05000000), blurRadius: 2, offset: Offset(0, 1)),
  ];

  List<BoxShadow> get shadow2 => const [
    BoxShadow(color: Color(0x12000000), blurRadius: 40, offset: Offset(0, 12)),
    BoxShadow(color: Color(0x08000000), blurRadius: 6, offset: Offset(0, 2)),
  ];

  @override
  PaperTheme copyWith({PaperColors? colors, PaperRadii? radii}) =>
      PaperTheme(colors: colors ?? this.colors, radii: radii ?? this.radii);

  @override
  PaperTheme lerp(ThemeExtension<PaperTheme>? other, double t) {
    if (other is! PaperTheme) return this;
    return PaperTheme(
      colors: colors.lerpTo(other.colors, t),
      radii: radii.lerpTo(other.radii, t),
    );
  }

  static PaperTheme of(BuildContext context) =>
      Theme.of(context).extension<PaperTheme>()!;
}

ThemeData buildPaperTheme({
  required PaperColors c,
  required Brightness brightness,
}) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    primaryContainer: c.accentSoft,
    onPrimaryContainer: c.accentStrong,
    secondary: c.accent2,
    onSecondary: c.onAccent,
    secondaryContainer: c.accentSoft,
    onSecondaryContainer: c.accentStrong,
    tertiary: c.success,
    onTertiary: isDark ? c.onAccent : Colors.white,
    error: c.danger,
    onError: Colors.white,
    surface: c.bg,
    onSurface: c.text,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface2,
    surfaceContainer: c.surface2,
    surfaceContainerHigh: c.surface3,
    surfaceContainerHighest: c.surface3,
    onSurfaceVariant: c.text2,
    outline: c.borderStrong,
    outlineVariant: c.border,
    shadow: const Color(0xFF000000),
    scrim: const Color(0x66000000),
    inverseSurface: c.text,
    onInverseSurface: c.bg,
    inversePrimary: c.accentStrong,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
  );

  final textTheme = base.textTheme.apply(
    bodyColor: c.text,
    displayColor: c.text,
  );

  return base.copyWith(
    textTheme: textTheme.copyWith(
      displaySmall: textTheme.displaySmall?.copyWith(
        fontSize: 40,
        height: 1.2,
        fontWeight: FontWeight.w600,
      ),
      headlineMedium: textTheme.headlineMedium?.copyWith(
        fontSize: 32,
        height: 1.25,
        fontWeight: FontWeight.w600,
      ),
      headlineSmall: textTheme.headlineSmall?.copyWith(
        fontSize: 24,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: textTheme.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.4,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: textTheme.titleMedium?.copyWith(
        fontSize: 16,
        height: 1.5,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.7),
      bodyMedium: textTheme.bodyMedium?.copyWith(fontSize: 14, height: 1.7),
      bodySmall: textTheme.bodySmall?.copyWith(
        fontSize: 12,
        height: 1.6,
        color: c.hint,
      ),
      labelLarge: textTheme.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(paperRadii.lg),
        side: BorderSide(color: c.cardLine),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: c.text,
      elevation: 0,
      centerTitle: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(paperRadii.xl),
      ),
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: c.text,
      ),
      contentTextStyle: TextStyle(fontSize: 14, height: 1.7, color: c.text2),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(paperRadii.xl),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: c.borderStrong),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: const StadiumBorder(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accentStrong,
        minimumSize: const Size(48, 48),
        shape: const StadiumBorder(),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.hint, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(paperRadii.md),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(paperRadii.md),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(paperRadii.md),
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.glass,
      surfaceTintColor: Colors.transparent,
      indicatorColor: c.accentSoft,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? c.accentStrong : c.text3,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? c.accentStrong : c.text3,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: c.rail,
      indicatorColor: c.accentSoft,
      selectedIconTheme: IconThemeData(color: c.accentStrong, size: 22),
      unselectedIconTheme: IconThemeData(color: c.text3, size: 22),
      selectedLabelTextStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: c.accentStrong,
      ),
      unselectedLabelTextStyle: TextStyle(fontSize: 11, color: c.text3),
      elevation: 0,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.text,
      contentTextStyle: TextStyle(color: c.bg, fontSize: 14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(paperRadii.md),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.progress,
      linearMinHeight: 8,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.text3,
      textColor: c.text,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    ),
    extensions: [PaperTheme(colors: c, radii: paperRadii)],
  );
}
