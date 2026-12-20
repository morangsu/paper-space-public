import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/review/review_input_mode.dart';
import 'package:paper_space/features/settings/settings_repository.dart';
import 'package:paper_space/features/tts/sherpa_model_manager.dart';
import 'package:paper_space/features/tts/tts_models.dart';
import 'package:paper_space/features/tts/tts_secret_store.dart';
import 'package:paper_space/features/tts/tts_settings_page.dart';
import 'package:paper_space/features/tts/tts_service.dart';

class _FakeModelManager extends SherpaModelManager {
  _FakeModelManager();

  bool installed = false;
  int downloadCalls = 0;
  int importCalls = 0;
  int deleteCalls = 0;

  @override
  Future<SherpaModelStatus> status() async =>
      SherpaModelStatus(installed: installed, directory: '/tmp/test-kokoro');

  int partialBytes = 0;

  @override
  Future<int> partialDownloadBytes() async => partialBytes;

  @override
  Future<void> download({
    String? mirrorUrl,
    void Function(int received, int total)? onProgress,
    TtsDownloadCancelToken? cancelToken,
  }) async {
    downloadCalls++;
    onProgress?.call(1, 2);
    onProgress?.call(2, 2);
    installed = true;
    partialBytes = 0;
  }

  @override
  Future<void> importArchive(File archive) async {
    importCalls++;
    installed = true;
  }

  @override
  Future<void> deleteModel() async {
    deleteCalls++;
    installed = false;
  }
}

class _Harness {
  _Harness({
    required this.db,
    required this.container,
    required this.secrets,
    required this.manager,
    required this.tts,
  });

  final AppDatabase db;
  final ProviderContainer container;
  final InMemoryTtsSecretStore secrets;
  final _FakeModelManager manager;
  final _FakeTtsService tts;
}

class _FakeTtsService extends TtsService {
  _FakeTtsService({
    required super.settings,
    required super.secrets,
    required super.modelManager,
  });

  int loadVoicesCalls = 0;
  TtsEngineKind? lastKind;
  Completer<List<TtsVoiceOption>>? pendingVoices;

  @override
  Future<List<TtsVoiceOption>> loadVoices(TtsEngineKind kind) async {
    loadVoicesCalls++;
    lastKind = kind;
    final pending = pendingVoices;
    if (pending != null) {
      pendingVoices = null;
      return pending.future;
    }
    return const [
      TtsVoiceOption(
        id: 'zh-CN-XiaoxiaoNeural',
        label: 'zh-CN-XiaoxiaoNeural · Female · zh-CN',
        locale: 'zh-CN',
      ),
    ];
  }
}

Future<_Harness> _pump(WidgetTester tester, {int initialPartial = 0}) async {
  final db = AppDatabase.inMemory();
  final secrets = InMemoryTtsSecretStore();
  final manager = _FakeModelManager()..partialBytes = initialPartial;
  final tts = _FakeTtsService(
    settings: () => const AppSettings(),
    secrets: secrets,
    modelManager: manager,
  );
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      ttsSecretStoreProvider.overrideWithValue(secrets),
      sherpaModelManagerProvider.overrideWithValue(manager),
      ttsServiceProvider.overrideWithValue(tts),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(db.close);
  addTearDown(tts.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
        home: const TtsSettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(
    db: db,
    container: container,
    secrets: secrets,
    manager: manager,
    tts: tts,
  );
}

Future<void> _selectEngine(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('tts-engine-dropdown')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  var attempts = 0;
  while (finder.evaluate().isEmpty && attempts < 20) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    attempts++;
  }
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
  }
  await tester.pumpAndSettle();
}

Future<void> _scrollToTop(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.drag(find.byType(ListView).last, const Offset(0, 400));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('启用开关持久化到 AppSettings', (tester) async {
    final h = await _pump(tester);
    final sw = find.byKey(const ValueKey('tts-enabled-switch'));
    expect(tester.widget<SwitchListTile>(sw).value, isFalse);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(sw).value, isTrue);
    final loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.ttsEnabled, isTrue);
  });

  testWidgets('听写模式在未启用朗读时禁用，启用后可切换并持久化', (tester) async {
    final h = await _pump(tester);
    final listening = find.byKey(const ValueKey('review-mode-listening'));
    await _scrollTo(tester, listening);
    expect(
      tester.widget<RadioListTile<ReviewInputMode>>(listening).enabled,
      isFalse,
    );

    await _scrollToTop(tester);
    final sw = find.byKey(const ValueKey('tts-enabled-switch'));
    expect(sw, findsOneWidget);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    await _scrollTo(tester, listening);
    expect(
      tester.widget<RadioListTile<ReviewInputMode>>(listening).enabled,
      isTrue,
    );
    await tester.tap(listening);
    await tester.pumpAndSettle();

    final loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.reviewInputMode, ReviewInputMode.listening);
  });

  testWidgets('切到 Azure 先弹出云端同意，确认后才改变引擎', (tester) async {
    final h = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('tts-engine-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Azure 在线').last);
    await tester.pumpAndSettle();
    expect(find.text('开启云端朗读？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    var loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.ttsEngine, TtsEngineKind.system);
    expect(loaded.ttsCloudConsent, isFalse);

    await _selectEngine(tester, 'Azure 在线');
    expect(find.text('开启云端朗读？'), findsOneWidget);
    await tester.tap(find.text('同意并开启'));
    await tester.pumpAndSettle();
    loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.ttsEngine, TtsEngineKind.azure);
    expect(loaded.ttsCloudConsent, isTrue);
  });

  testWidgets('切换引擎后，旧的音色读取结果不会污染新引擎', (tester) async {
    final h = await _pump(tester);
    final pending = Completer<List<TtsVoiceOption>>();
    h.tts.pendingVoices = pending;
    final refresh = find.byKey(const ValueKey('tts-system-voices-refresh'));
    await _scrollTo(tester, refresh);
    await tester.tap(refresh);
    await tester.pump();
    expect(h.tts.loadVoicesCalls, 1);

    await _scrollToTop(tester);
    await _selectEngine(tester, 'Azure 在线');
    await tester.tap(find.text('同意并开启'));
    await tester.pumpAndSettle();

    pending.complete(const [
      TtsVoiceOption(id: 'stale', label: 'Stale-System-Voice', locale: 'zh-CN'),
    ]);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('自动（zh-CN-XiaoxiaoNeural）'));
    await tester.tap(find.text('自动（zh-CN-XiaoxiaoNeural）').last);
    await tester.pumpAndSettle();
    expect(find.text('Stale-System-Voice'), findsNothing);
  });

  testWidgets('切到 Kokoro 不会自动下载模型，按钮才下载', (tester) async {
    final h = await _pump(tester);
    await _selectEngine(tester, 'Kokoro 离线');
    expect(h.manager.downloadCalls, 0);
    final download = find.byKey(const ValueKey('tts-sherpa-download'));
    await _scrollTo(tester, download);
    expect(
      find.text('模型未安装。约 147MB 下载，解压后约 215MB，请预留约 400MB 空间。'),
      findsOneWidget,
    );
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(h.manager.downloadCalls, 1);
    expect(await h.manager.status().then((s) => s.installed), isTrue);
  });

  testWidgets('已有部分下载文件时按钮显示继续下载模型', (tester) async {
    await _pump(tester, initialPartial: 4096);
    await _selectEngine(tester, 'Kokoro 离线');
    final download = find.byKey(const ValueKey('tts-sherpa-download'));
    await _scrollTo(tester, download);
    expect(find.text('继续下载模型'), findsOneWidget);
  });
  testWidgets('Azure Key 只写安全存储，不进入 app_settings', (tester) async {
    final h = await _pump(tester);
    await _selectEngine(tester, 'Azure 在线');
    await tester.tap(find.text('同意并开启'));
    await tester.pumpAndSettle();
    final region = find.byKey(const ValueKey('tts-azure-region-field'));
    final key = find.byKey(const ValueKey('tts-azure-key-field'));
    await _scrollTo(tester, region);
    await tester.enterText(region, 'eastasia');
    await tester.enterText(key, 'secret-azure-key');
    final save = find.byKey(const ValueKey('tts-azure-save'));
    await _scrollTo(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(await h.secrets.readAzureKey(), 'secret-azure-key');
    final loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.ttsAzureRegion, 'eastasia');
    expect(loaded.ttsAzureVoice, '');
    final rows = await h.db.select(h.db.appSettings).get();
    expect(rows.any((row) => row.value.contains('secret-azure-key')), isFalse);
  });

  testWidgets('Azure 保存并测试连接：保存当前 Key/Region 并读取音色', (tester) async {
    final h = await _pump(tester);
    await _selectEngine(tester, 'Azure 在线');
    await tester.tap(find.text('同意并开启'));
    await tester.pumpAndSettle();
    final region = find.byKey(const ValueKey('tts-azure-region-field'));
    final key = find.byKey(const ValueKey('tts-azure-key-field'));
    await _scrollTo(tester, region);
    await tester.enterText(region, 'eastasia');
    await tester.enterText(key, 'secret-azure-key');
    final test = find.byKey(const ValueKey('tts-azure-test'));
    await _scrollTo(tester, test);
    await tester.tap(test);
    await tester.pumpAndSettle();
    expect(h.tts.loadVoicesCalls, 1);
    expect(h.tts.lastKind, TtsEngineKind.azure);
    expect(await h.secrets.readAzureKey(), 'secret-azure-key');
    final loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.ttsAzureRegion, 'eastasia');
    expect(find.text('Azure 连接成功，读到 1 个音色'), findsOneWidget);
  });

  testWidgets('Azure Region 非法时拒绝保存和测试，不发请求', (tester) async {
    final h = await _pump(tester);
    await _selectEngine(tester, 'Azure 在线');
    await tester.tap(find.text('同意并开启'));
    await tester.pumpAndSettle();
    final region = find.byKey(const ValueKey('tts-azure-region-field'));
    final key = find.byKey(const ValueKey('tts-azure-key-field'));
    await _scrollTo(tester, region);
    await tester.enterText(region, 'evil.example/path');
    await tester.enterText(key, 'secret-azure-key');
    final test = find.byKey(const ValueKey('tts-azure-test'));
    await _scrollTo(tester, test);
    await tester.tap(test);
    await tester.pumpAndSettle();
    expect(h.tts.loadVoicesCalls, 0);
    expect(await h.secrets.readAzureKey(), isNull);
    final loaded = await h.container.read(settingsRepositoryProvider).load();
    expect(loaded.ttsAzureRegion, isEmpty);
    expect(find.textContaining('Azure Region 格式不对'), findsWidgets);
  });
}
