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

  Future<void> _put(String key, String value) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value),
        );
  }
}
