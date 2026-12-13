import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/ai_config_store.dart';
import 'package:paper_space/features/ai/ai_secret_store.dart';

void main() {
  late AppDatabase db;
  late AiCloudConfigStore store;

  setUp(() async {
    db = AppDatabase.inMemory();
    store = AiCloudConfigStore(db);
  });

  tearDown(() async => db.close());

  test('从未配置过时：默认 DeepSeek + deepseek-flash，且开关关闭', () async {
    final config = await store.load();
    expect(config.enabled, isFalse);
    expect(config.provider, AiProvider.deepseek);
    expect(config.effectiveBaseUrl, 'https://api.deepseek.com/v1');
    expect(config.effectiveModel, 'deepseek-flash');
  });

  test('保存后能读回厂商、模型、地址与开关', () async {
    await store.save(
      const AiCloudConfig(
        enabled: true,
        provider: AiProvider.deepseek,
        model: 'deepseek-v4-pro',
        baseUrl: 'https://api.deepseek.com/v1',
      ),
    );
    final config = await store.load(hasApiKey: true);
    expect(config.enabled, isTrue);
    expect(config.provider, AiProvider.deepseek);
    expect(config.effectiveModel, 'deepseek-v4-pro');
    expect(config.hasApiKey, isTrue);
    expect(config.isReady, isTrue);
  });

  test('没有密钥时 isReady 为 false（缺密钥不能发请求）', () async {
    await store.save(
      const AiCloudConfig(enabled: true, provider: AiProvider.deepseek),
    );
    final config = await store.load();
    expect(config.hasApiKey, isFalse);
    expect(config.isReady, isFalse);
  });

  test('自定义厂商没有默认值，必须自己填才能 ready', () async {
    await store.save(
      const AiCloudConfig(enabled: true, provider: AiProvider.custom),
    );
    final config = await store.load(hasApiKey: true);
    expect(config.effectiveBaseUrl, isEmpty);
    expect(config.effectiveModel, isEmpty);
    expect(config.isReady, isFalse);
  });

  test('模型 ID 有对应的展示名', () {
    expect(modelDisplayName('deepseek-flash'), 'DeepSeek V4.1 Flash');
    expect(modelDisplayName('deepseek-v4-pro'), 'DeepSeek V4 Pro');
    expect(modelDisplayName('whatever'), 'whatever');
  });
}
