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
  });

  final AppThemeMode themeMode;
  final double fontScale;
  final bool reducedMotion;
  final int? currentDeckId;
  final int seededVersion;

  /// 首启引导是否已看过（附录 G）；只写这一个键，不改 schema。
  final bool onboardingDone;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    double? fontScale,
    bool? reducedMotion,
    int? currentDeckId,
    bool clearCurrentDeck = false,
    int? seededVersion,
    bool? onboardingDone,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    fontScale: fontScale ?? this.fontScale,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    currentDeckId: clearCurrentDeck ? null : (currentDeckId ?? this.currentDeckId),
    seededVersion: seededVersion ?? this.seededVersion,
    onboardingDone: onboardingDone ?? this.onboardingDone,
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
    });
  }

  Future<void> _put(String key, String value) async {
    await _db.into(_db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value),
    );
  }
}
