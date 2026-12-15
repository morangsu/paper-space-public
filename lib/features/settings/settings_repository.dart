import '../../core/db/database.dart';

enum AppThemeMode { system, light, dark }

class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.fontScale = 1.0,
    this.reducedMotion = false,
    this.currentDeckId,
    this.seededVersion = 0,
    this.onboardingDone = false,
    this.startPage = 'overview',
    this.navOrder = const ['settings', 'ai', 'overview', 'review', 'library'],
    this.audioAutoPlay = false,
  });

  final AppThemeMode themeMode;
  final double fontScale;
  final bool reducedMotion;
  final int? currentDeckId;
  final int seededVersion;

  /// 首启引导是否已看过（附录 G）；只写这一个键，不改 schema。
  final bool onboardingDone;

  /// v2 契约 §7.4：启动页（overview/review/library/ai/settings），默认总览。
  final String startPage;

  /// v2 契约 §7.3：手机端底部导航顺序（只影响 <640），默认 设置·AI·总览·复习·卡库。
  final List<String> navOrder;

  /// v3.2 契约 §2.12：正面音频自动播放。
  ///
  /// **默认关**——契约原话「复习时突然出声很吓人，需要你自己开」。
  final bool audioAutoPlay;

  /// 启动页对应的路由。
  String get startLocation => switch (startPage) {
    'review' => '/review',
    'library' => '/library',
    'ai' => '/ai',
    'settings' => '/settings',
    _ => '/overview',
  };

  AppSettings copyWith({
    AppThemeMode? themeMode,
    double? fontScale,
    bool? reducedMotion,
    int? currentDeckId,
    bool clearCurrentDeck = false,
    int? seededVersion,
    bool? onboardingDone,
    String? startPage,
    List<String>? navOrder,
    bool? audioAutoPlay,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    fontScale: fontScale ?? this.fontScale,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    currentDeckId: clearCurrentDeck
        ? null
        : (currentDeckId ?? this.currentDeckId),
    seededVersion: seededVersion ?? this.seededVersion,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    startPage: startPage ?? this.startPage,
    navOrder: navOrder ?? this.navOrder,
    audioAutoPlay: audioAutoPlay ?? this.audioAutoPlay,
  );
}

abstract interface class SettingsRepository {
  Future<AppSettings> load();

  Future<void> save(AppSettings settings);
}

class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._db);

  final AppDatabase _db;

  static const _themeKey = 'theme_mode';
  static const _fontKey = 'font_scale';
  static const _motionKey = 'reduced_motion';
  static const _deckKey = 'current_deck_id';
  static const _seedKey = 'seeded_version';
  static const _onboardingKey = 'onboarding_done';
  static const _startPageKey = 'start_page';
  static const _navOrderKey = 'nav_order';
  static const _audioAutoPlayKey = 'audio_auto_play';

  @override
  Future<AppSettings> load() async {
    final rows = await _db.select(_db.appSettings).get();
    final map = {for (final row in rows) row.key: row.value};
    return AppSettings(
      themeMode: switch (map[_themeKey]) {
        'light' => AppThemeMode.light,
        'dark' => AppThemeMode.dark,
        _ => AppThemeMode.system,
      },
      fontScale: double.tryParse(map[_fontKey] ?? '') ?? 1.0,
      reducedMotion: map[_motionKey] == 'true',
      currentDeckId: int.tryParse(map[_deckKey] ?? ''),
      seededVersion: int.tryParse(map[_seedKey] ?? '') ?? 0,
      onboardingDone: map[_onboardingKey] == 'true',
      startPage: _validStartPage(map[_startPageKey]),
      navOrder: _parseNavOrder(map[_navOrderKey]),
      audioAutoPlay: map[_audioAutoPlayKey] == 'true',
    );
  }

  @override
  Future<void> save(AppSettings settings) async {
    await _db.transaction(() async {
      await _put(_themeKey, switch (settings.themeMode) {
        AppThemeMode.system => 'system',
        AppThemeMode.light => 'light',
        AppThemeMode.dark => 'dark',
      });
      await _put(_fontKey, settings.fontScale.toStringAsFixed(2));
      await _put(_motionKey, settings.reducedMotion ? 'true' : 'false');
      if (settings.currentDeckId != null) {
        await _put(_deckKey, settings.currentDeckId.toString());
      }
      await _put(_seedKey, settings.seededVersion.toString());
      await _put(_onboardingKey, settings.onboardingDone ? 'true' : 'false');
      await _put(_startPageKey, settings.startPage);
      await _put(_navOrderKey, settings.navOrder.join(','));
      await _put(_audioAutoPlayKey, settings.audioAutoPlay ? 'true' : 'false');
    });
  }

  static const _startPages = {
    'overview',
    'review',
    'library',
    'ai',
    'settings',
  };

  /// 未知值一律回落到总览，避免坏配置把 App 卡在空路由。
  String _validStartPage(String? raw) =>
      _startPages.contains(raw) ? raw! : 'overview';

  /// 逗号分隔；缺项/重复/未知项交给 [orderedNavDestinations] 补齐。
  List<String> _parseNavOrder(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const ['settings', 'ai', 'overview', 'review', 'library'];
    }
    final parts = raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts.isEmpty
        ? const ['settings', 'ai', 'overview', 'review', 'library']
        : parts;
  }

  Future<void> _put(String key, String value) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value),
        );
  }
}
