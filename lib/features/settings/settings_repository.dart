import '../../core/db/database.dart';
import '../review/review_input_mode.dart';
import '../tts/tts_models.dart';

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
    this.ttsEnabled = false,
    this.ttsEngine = TtsEngineKind.system,
    this.ttsAutoReadFront = false,
    this.ttsAutoReadBack = false,
    this.ttsRate = 1.0,
    this.ttsLocale = 'zh-CN',
    this.ttsSystemVoice = '',
    this.ttsAzureRegion = '',
    this.ttsAzureVoice = '',
    this.ttsSherpaSpeakerId = 3,
    this.ttsMirrorUrl = '',
    this.ttsCloudConsent = false,
    this.reviewInputMode = ReviewInputMode.normal,
    this.lastBackupAt,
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

  /// v3.24 朗读与听写。全部存 app_settings，不新增 schema。
  final bool ttsEnabled;
  final TtsEngineKind ttsEngine;
  final bool ttsAutoReadFront;
  final bool ttsAutoReadBack;
  final double ttsRate;
  final String ttsLocale;
  final String ttsSystemVoice;
  final String ttsAzureRegion;
  final String ttsAzureVoice;
  final int ttsSherpaSpeakerId;
  final String ttsMirrorUrl;

  /// 云端朗读需要用户明确同意（文本会离开设备）。
  final bool ttsCloudConsent;

  /// v3.24 默写/听写：复习页的输入方式，默认普通复习。
  final ReviewInputMode reviewInputMode;

  /// 最近一次完整备份导出成功的时间（毫秒 Unix 时间戳）；用于总览备份提醒。
  final int? lastBackupAt;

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
    bool? ttsEnabled,
    TtsEngineKind? ttsEngine,
    bool? ttsAutoReadFront,
    bool? ttsAutoReadBack,
    double? ttsRate,
    String? ttsLocale,
    String? ttsSystemVoice,
    String? ttsAzureRegion,
    String? ttsAzureVoice,
    int? ttsSherpaSpeakerId,
    String? ttsMirrorUrl,
    bool? ttsCloudConsent,
    ReviewInputMode? reviewInputMode,
    int? lastBackupAt,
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
    ttsEnabled: ttsEnabled ?? this.ttsEnabled,
    ttsEngine: ttsEngine ?? this.ttsEngine,
    ttsAutoReadFront: ttsAutoReadFront ?? this.ttsAutoReadFront,
    ttsAutoReadBack: ttsAutoReadBack ?? this.ttsAutoReadBack,
    ttsRate: ttsRate ?? this.ttsRate,
    ttsLocale: ttsLocale ?? this.ttsLocale,
    ttsSystemVoice: ttsSystemVoice ?? this.ttsSystemVoice,
    ttsAzureRegion: ttsAzureRegion ?? this.ttsAzureRegion,
    ttsAzureVoice: ttsAzureVoice ?? this.ttsAzureVoice,
    ttsSherpaSpeakerId: ttsSherpaSpeakerId ?? this.ttsSherpaSpeakerId,
    ttsMirrorUrl: ttsMirrorUrl ?? this.ttsMirrorUrl,
    ttsCloudConsent: ttsCloudConsent ?? this.ttsCloudConsent,
    reviewInputMode: reviewInputMode ?? this.reviewInputMode,
    lastBackupAt: lastBackupAt ?? this.lastBackupAt,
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
  static const _ttsEnabledKey = 'tts_enabled';
  static const _ttsEngineKey = 'tts_engine';
  static const _ttsAutoReadFrontKey = 'tts_auto_read_front';
  static const _ttsAutoReadBackKey = 'tts_auto_read_back';
  static const _ttsRateKey = 'tts_rate';
  static const _ttsLocaleKey = 'tts_locale';
  static const _ttsSystemVoiceKey = 'tts_system_voice';
  static const _ttsAzureRegionKey = 'tts_azure_region';
  static const _ttsAzureVoiceKey = 'tts_azure_voice';
  static const _ttsSherpaSpeakerKey = 'tts_sherpa_speaker_id';
  static const _ttsMirrorUrlKey = 'tts_mirror_url';
  static const _ttsCloudConsentKey = 'tts_cloud_consent';
  static const _reviewInputModeKey = 'review_input_mode';
  static const _lastBackupAtKey = 'last_backup_at';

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
      ttsEnabled: map[_ttsEnabledKey] == 'true',
      ttsEngine: TtsEngineKind.fromWire(map[_ttsEngineKey]),
      ttsAutoReadFront: map[_ttsAutoReadFrontKey] == 'true',
      ttsAutoReadBack: map[_ttsAutoReadBackKey] == 'true',
      ttsRate: (double.tryParse(map[_ttsRateKey] ?? '') ?? 1.0)
          .clamp(0.5, 2.0)
          .toDouble(),
      ttsLocale: (map[_ttsLocaleKey] ?? '').trim().isEmpty
          ? 'zh-CN'
          : map[_ttsLocaleKey]!.trim(),
      ttsSystemVoice: map[_ttsSystemVoiceKey] ?? '',
      ttsAzureRegion: map[_ttsAzureRegionKey] ?? '',
      ttsAzureVoice: map[_ttsAzureVoiceKey] ?? '',
      ttsSherpaSpeakerId: (int.tryParse(map[_ttsSherpaSpeakerKey] ?? '') ?? 3)
          .clamp(0, 102),
      ttsMirrorUrl: map[_ttsMirrorUrlKey] ?? '',
      ttsCloudConsent: map[_ttsCloudConsentKey] == 'true',
      reviewInputMode: ReviewInputMode.fromWire(map[_reviewInputModeKey]),
      lastBackupAt: int.tryParse(map[_lastBackupAtKey] ?? ''),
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
      await _put(_ttsEnabledKey, settings.ttsEnabled ? 'true' : 'false');
      await _put(_ttsEngineKey, settings.ttsEngine.wire);
      await _put(
        _ttsAutoReadFrontKey,
        settings.ttsAutoReadFront ? 'true' : 'false',
      );
      await _put(
        _ttsAutoReadBackKey,
        settings.ttsAutoReadBack ? 'true' : 'false',
      );
      await _put(_ttsRateKey, settings.ttsRate.toStringAsFixed(2));
      await _put(_ttsLocaleKey, settings.ttsLocale);
      await _put(_ttsSystemVoiceKey, settings.ttsSystemVoice);
      await _put(_ttsAzureRegionKey, settings.ttsAzureRegion);
      await _put(_ttsAzureVoiceKey, settings.ttsAzureVoice);
      await _put(_ttsSherpaSpeakerKey, settings.ttsSherpaSpeakerId.toString());
      await _put(_ttsMirrorUrlKey, settings.ttsMirrorUrl);
      await _put(
        _ttsCloudConsentKey,
        settings.ttsCloudConsent ? 'true' : 'false',
      );
      await _put(_reviewInputModeKey, settings.reviewInputMode.wire);
      if (settings.lastBackupAt != null) {
        await _put(_lastBackupAtKey, settings.lastBackupAt.toString());
      }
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
