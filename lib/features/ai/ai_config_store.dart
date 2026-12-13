import '../../core/db/database.dart';
import 'ai_secret_store.dart';

/// 云端配置的本机持久化（契约 §3.8）。
///
/// 写 `app_settings` 键值表，**不新增 schema**，也**不碰密钥**：
/// 密钥始终由 [AiSecretStore] 加密保管，不进数据库、不进备份。
class AiCloudConfigStore {
  AiCloudConfigStore(this._db);

  final AppDatabase _db;

  static const _enabledKey = 'ai_cloud_enabled';
  static const _providerKey = 'ai_cloud_provider';
  static const _modelKey = 'ai_cloud_model';
  static const _baseUrlKey = 'ai_cloud_base_url';

  /// 会话页宽屏是否常驻会话列表（契约 §3.6 / §7.12，默认开）。
  static const _wideSessionListKey = 'ai_wide_session_list';

  /// 「把这条记下来吗？」是否默认就记（契约 §3.6 记忆定位，默认开）。
  static const _rememberMemoryKey = 'ai_remember_memory_by_default';

  /// 读配置；缺项一律回落到厂商预设（DeepSeek / deepseek-flash）。
  Future<AiCloudConfig> load({bool hasApiKey = false}) async {
    final rows = await _db
        .customSelect('SELECT key, value FROM app_settings')
        .get();
    final map = <String, String>{
      for (final row in rows)
        row.read<String>('key'): row.read<String>('value'),
    };
    final provider = AiProvider.fromWire(map[_providerKey]);
    final model = (map[_modelKey] ?? '').trim();
    final baseUrl = (map[_baseUrlKey] ?? '').trim();
    return AiCloudConfig(
      enabled: map[_enabledKey] == 'true',
      provider: provider,
      model: model.isEmpty ? provider.defaultModel : model,
      baseUrl: baseUrl.isEmpty ? provider.defaultBaseUrl : baseUrl,
      hasApiKey: hasApiKey,
    );
  }

  Future<void> save(AiCloudConfig config) async {
    await _db.transaction(() async {
      await _put(_enabledKey, config.enabled ? 'true' : 'false');
      await _put(_providerKey, config.provider.wire);
      await _put(_modelKey, config.model.trim());
      await _put(_baseUrlKey, config.baseUrl.trim());
    });
  }

  /// 读一个布尔开关；缺项回落到 [fallback]。
  ///
  /// 这两类开关**不是云端配置**（与密钥、厂商无关），只是本机界面偏好，
  /// 所以单独存取，不进 [AiCloudConfig]。
  Future<bool> _loadFlag(String key, bool fallback) async {
    final rows = await _db
        .customSelect('SELECT key, value FROM app_settings')
        .get();
    for (final row in rows) {
      if (row.read<String>('key') == key) {
        return row.read<String>('value') == 'true';
      }
    }
    return fallback;
  }

  /// 会话页是否在宽屏常驻会话列表（契约 §7.12，默认开）。
  Future<bool> loadWideSessionList() => _loadFlag(_wideSessionListKey, true);

  Future<void> saveWideSessionList(bool value) =>
      _put(_wideSessionListKey, value ? 'true' : 'false');

  /// 「把这条记下来吗？」是否默认就记、不再逐条反问（契约 §3.6）。
  ///
  /// **默认 false**：契约要求「需用户点确认才写入」，所以默认每次都问；
  /// 开关只是给嫌麻烦的人少点一次。
  Future<bool> loadRememberMemoryByDefault() =>
      _loadFlag(_rememberMemoryKey, false);

  Future<void> saveRememberMemoryByDefault(bool value) =>
      _put(_rememberMemoryKey, value ? 'true' : 'false');

  Future<void> _put(String key, String value) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value),
        );
  }
}
