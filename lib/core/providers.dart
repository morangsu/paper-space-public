import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/ai/ai_config_store.dart';
import '../features/ai/ai_recall.dart';
import '../features/ai/ai_repository.dart';
import '../features/ai/ai_secret_store.dart';
import '../features/ai/embedding_index.dart';
import '../features/ai/prompt_store.dart';
import '../features/ai/vector_recall.dart';
import '../features/cards/media_store.dart';
import '../features/cards/templates.dart';
import '../features/review/mix_settings_store.dart';
import '../features/cards/card_history_repository.dart';
import '../features/cards/card_repository_impl.dart';
import '../features/cards/models.dart';
import '../features/decks/deck_repository_impl.dart';
import '../features/decks/deck_tree.dart';
import '../features/decks/models.dart';
import '../features/import/import_service.dart';
import 'option_shuffle_store.dart';
import '../features/practice/practice_database.dart';
import '../features/practice/practice_models.dart';
import '../features/practice/practice_repository.dart';
import '../features/practice/practice_sqlite_store.dart';
import '../features/practice/practice_store.dart';
import '../features/practice/practice_sync_secret_store.dart';
import '../features/practice/practice_sync_service.dart';
import '../features/practice/practice_sync_settings.dart';
import '../features/review/review_repository.dart';
import '../features/review/review_repository_impl.dart';
import '../features/review/fsrs_optimizer.dart';
import '../features/settings/export_service.dart';
import '../features/settings/reminder_service.dart';
import '../features/settings/reminder_settings.dart';
import '../features/settings/restore_service.dart';
import '../features/settings/seed_service.dart';
import '../features/tags/tag_repository.dart';
import '../features/stats/stats_repository.dart';
import '../features/sync/sync_medium.dart';
import '../features/sync/sync_provider.dart';
import '../features/sync/sync_service.dart';
import '../features/sync/sync_settings.dart';
import '../features/sync/sync_secret_store.dart';
import '../features/trash/trash_repository.dart';
import '../features/settings/settings_repository.dart';
import '../features/tts/sherpa_model_manager.dart';
import '../features/tts/tts_secret_store.dart';
import '../features/tts/tts_service.dart';
import 'db/database.dart';

/// Riverpod 3 移除了 AsyncValue.valueOrNull，这里保留旧名以便页面代码简洁。
extension AsyncValueOrNull<T> on AsyncValue<T> {
  T? get valueOrNull => value;
}

/// 必须在 main()/测试 中用真实 AppDatabase override。
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider 未注入'),
);

final deckRepositoryProvider = Provider<DeckRepository>(
  (ref) => DriftDeckRepository(ref.watch(databaseProvider)),
);

final cardRepositoryProvider = Provider<CardRepository>(
  (ref) => DriftCardRepository(ref.watch(databaseProvider)),
);

final cardHistoryRepositoryProvider = Provider<CardHistoryRepository>(
  (ref) => DriftCardHistoryRepository(
    ref.watch(databaseProvider),
    ref.watch(cardRepositoryProvider),
  ),
);

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => DriftReviewRepository(ref.watch(databaseProvider)),
);

/// FSRS 参数优化器网关（只读分析；应用由页面确认后写回牌组配置）。
final fsrsOptimizerGatewayProvider = Provider<FsrsOptimizerGateway>(
  (ref) => FsrsOptimizerService(ref.watch(databaseProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => DriftSettingsRepository(ref.watch(databaseProvider)),
);

/// v3.24 TTS：Azure Key 只进 secure storage，模型只由用户触发下载/导入。
final ttsSecretStoreProvider = Provider<TtsSecretStore>(
  (ref) => SecureTtsSecretStore(),
);

final sherpaModelManagerProvider = Provider<SherpaModelManager>(
  (ref) => SherpaModelManager(),
);

final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = TtsService(
    settings: () =>
        ref.read(settingsProvider).valueOrNull ?? const AppSettings(),
    secrets: ref.watch(ttsSecretStoreProvider),
    modelManager: ref.watch(sherpaModelManagerProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final seedServiceProvider = Provider<SeedService>(
  (ref) => SeedService(ref.watch(databaseProvider)),
);

final exportServiceProvider = Provider<ExportService>(
  (ref) => ExportService(
    ref.watch(databaseProvider),
    media: ref.watch(mediaStoreProvider),
  ),
);

final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(
    ref.watch(databaseProvider),
    media: ref.watch(mediaStoreProvider),
  ),
);

final trashRepositoryProvider = Provider<TrashRepository>(
  (ref) => DriftTrashRepository(ref.watch(databaseProvider)),
);

final restoreServiceProvider = Provider<RestoreService>(
  (ref) => RestoreService(
    ref.watch(databaseProvider),
    media: ref.watch(mediaStoreProvider),
  ),
);

final tagRepositoryProvider = Provider<TagRepository>(
  (ref) => DriftTagRepository(ref.watch(databaseProvider)),
);

final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => DriftStatsRepository(ref.watch(databaseProvider)),
);

/// 刷题模块：独立 SQLite（`practice.sqlite`），不进入主库 schema，不使用 FSRS。
final practiceDatabaseProvider = Provider<PracticeDatabase>((ref) {
  final db = PracticeDatabase(openPracticeDatabase());
  ref.onDispose(db.close);
  return db;
});

/// 首次读取时把旧的 `practice_v1.json` 幂等迁入刷题 SQLite。
final practiceStoreProvider = Provider<PracticeStore>(
  (ref) => DriftPracticeStore(
    ref.watch(practiceDatabaseProvider),
    legacyStore: FilePracticeStore(),
  ),
);

final practiceRepositoryProvider = Provider<PracticeRepository>(
  (ref) => PracticeRepository(ref.watch(practiceStoreProvider)),
);

final practiceDataProvider = FutureProvider<PracticeData>(
  (ref) => ref.watch(practiceRepositoryProvider).load(),
);

/// 刷题同步：独立于 FSRS 的账号/Token、口令、包格式与配置。
final practiceSyncSecretStoreProvider = Provider<PracticeSyncSecretStore>(
  (ref) => SecurePracticeSyncSecretStore(),
);

final practiceSyncSettingsRepositoryProvider =
    Provider<PracticeSyncSettingsRepository>(
      (ref) => PracticeSyncSettingsRepository(
        ref.watch(practiceDatabaseProvider),
        secrets: ref.watch(practiceSyncSecretStoreProvider),
      ),
    );

final practiceSyncServiceProvider = Provider<PracticeSyncService>(
  (ref) => PracticeSyncService(
    ref.watch(practiceDatabaseProvider),
    ref.watch(practiceSyncSettingsRepositoryProvider),
  ),
);

/// 阶段④：AI 数据层。
final aiRepositoryProvider = Provider<AiRepository>(
  (ref) => DriftAiRepository(ref.watch(databaseProvider)),
);

/// 云端密钥存储（默认走 Keystore + AES-GCM；测试可 override 成内存实现）。
final aiSecretStoreProvider = Provider<AiSecretStore>(
  (ref) => EncryptedAiSecretStore(),
);

/// 云端配置（厂商 / 模型 / Base URL / 开关）：存 app_settings，不新增 schema。
final aiCloudConfigStoreProvider = Provider<AiCloudConfigStore>(
  (ref) => AiCloudConfigStore(ref.watch(databaseProvider)),
);

/// 向量召回（ADR-001 B + v3.5 ANN 索引）。
///
/// 单独暴露一个 provider 是为了让设置页能调「重建向量索引」——
/// 它必须和提问时用的是**同一个**索引缓存，否则重建完提问还是走旧索引。
final vectorRecallProvider = Provider<VectorRecall>(
  (ref) => VectorRecall(ref.watch(databaseProvider)),
);

/// 本地检索召回（ADR-001 B）：语义向量优先，关键词兜底，全程不发网络。
final aiRecallServiceProvider = Provider<AiRecallService>(
  (ref) => AiRecallService(
    ref.watch(cardRepositoryProvider),
    // 复用同一个 VectorRecall：它持有 AnnIndexStore 的缓存，
    // 各自 new 一个就等于每次提问都从空索引开始。
    vectors: ref.watch(vectorRecallProvider),
  ),
);

/// 媒体文件（v3.1.1 图片 / v3.2 音频）。
final mediaStoreProvider = Provider<MediaStore>((ref) => MediaStore());

/// 卡片模板（v3.1，复用 app_settings 键值表，不新增 schema）。
final templateStoreProvider = Provider<TemplateStore>(
  (ref) => TemplateStore(ref.watch(databaseProvider)),
);

/// 复习提醒（v3.12，复用 app_settings 键值表，不新增 schema）。
final reminderSettingsRepositoryProvider = Provider<ReminderSettingsRepository>(
  (ref) => ReminderSettingsRepository(ref.watch(databaseProvider)),
);

/// 提醒调度器。整个 App 共用一个实例：通知渠道和已排的闹钟都是全局的，
/// 各页面各 new 一个会互相覆盖。
final reminderServiceProvider = Provider<ReminderService>(
  (ref) => ReminderService(ref.watch(databaseProvider)),
);

/// 混合复习设置（v3.0.1，复用 app_settings 键值表，不新增 schema）。
final mixSettingsStoreProvider = Provider<MixSettingsStore>(
  (ref) => MixSettingsStore(ref.watch(databaseProvider)),
);

/// 可编辑的默认提示词（复用 app_settings 键值表，不新增 schema）。
final promptStoreProvider = Provider<PromptStore>(
  (ref) => PromptStore(ref.watch(databaseProvider)),
);

/// 向量索引补齐（ADR-001 B 的增量更新侧）：把 embedding 为空/过期的卡补上向量。
final embeddingIndexerProvider = Provider<EmbeddingIndexer>(
  (ref) => EmbeddingIndexer(ref.watch(databaseProvider)),
);

final syncSettingsRepositoryProvider = Provider<SyncSettingsRepository>(
  (ref) => SyncSettingsRepository(
    ref.watch(databaseProvider),
    secrets: SecureSyncSecretStore(),
  ),
);

final syncServiceProvider = Provider<SyncService>(
  (ref) => SyncService(ref.watch(databaseProvider)),
);

/// 启动自动同步选介质（目录/WebDAV/GitHub/Gitee）。
///
/// 默认走 [providerFor]；测试可覆盖它来指向临时目录，避免碰平台通道。
final syncProviderResolverProvider =
    Provider<Future<SyncProvider?> Function(SyncSettings)>(
      (ref) => providerFor,
    );

/// 启动自动同步的「本次 App 运行只跑一次」闸门。
///
/// 同步 bootstrap 挂在主壳上：从结算页、刷题页等壳外路由返回时主壳会重建，
/// initState 会再次触发启动同步。同步合并会关闭进行中的复习会话，刚开的
/// 新会话会被误关，表现为结算页点「继续复习」后评分无效。
class StartupAutoSyncGate extends Notifier<bool> {
  @override
  bool build() => false;

  bool claim() {
    if (state) return false;
    state = true;
    return true;
  }
}

final startupMainAutoSyncGateProvider =
    NotifierProvider<StartupAutoSyncGate, bool>(StartupAutoSyncGate.new);

final startupPracticeAutoSyncGateProvider =
    NotifierProvider<StartupAutoSyncGate, bool>(StartupAutoSyncGate.new);

/// 数据变更版本号：写操作（建卡/删卡/导入/恢复/回收站）自增，
/// 长驻页面（卡库、统计）监听它重新取数，避免 shell tab 保活导致界面停在旧数据。
class DataRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevision, int>(
  DataRevision.new,
);

/// 「再学 N 张新卡」的一次性请求（v3.8）。
///
/// 为什么用 provider 而不是路由参数：这个额度只对**紧接着开的那一批**生效，
/// 用完就该消失。挂在路由上，用户返回再进就会重复生效；
/// 存在这里由 ReviewPage 的 _start() 取走并清零，语义正好是「一次性」。
class ExtraNewRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request(int count) => state = count;

  /// 取走并清零。没申请过就是 0，不影响普通开批。
  int take() {
    final value = state;
    if (value != 0) state = 0;
    return value;
  }
}

final extraNewRequestProvider = NotifierProvider<ExtraNewRequest, int>(
  ExtraNewRequest.new,
);

/// 恢复期间的维护态：UI 禁止开始复习（§10.1 第 1 条）。
class RestoreGate extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final restoreGateProvider = NotifierProvider<RestoreGate, bool>(
  RestoreGate.new,
);

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() {
    // 复用它已经发起的那次读取（见 settingsBootstrapProvider），
    // 别再查一次库——那是首帧之后立刻要用的数据。
    final bootstrap = ref.watch(settingsBootstrapProvider);
    if (bootstrap != null) {
      // 超时兜底：数据库打开失败时 Drift 的 Future 可能永远不完成，
      // 那样界面会停在同色占位上一动不动（真机踩到过）。
      // 与其无限等，不如 8 秒后报错，至少让用户看到「本机数据打不开」并重试。
      return _withTimeout(
        bootstrap,
        const Duration(seconds: 8),
        '读取本机设置超时（数据库可能打不开）',
      );
    }
    return ref.watch(settingsRepositoryProvider).load();
  }

  Future<void> mutate(AppSettings Function(AppSettings current) change) async {
    final current = state.valueOrNull ?? const AppSettings();
    final next = change(current);
    state = AsyncValue.data(next);
    await ref.read(settingsRepositoryProvider).save(next);
  }

  Future<void> selectDeck(int deckId) =>
      mutate((s) => s.copyWith(currentDeckId: deckId));
}

/// main 里已经发起的那次「读设置」，交给 controller 复用。
///
/// 这样 runApp 可以先于设置就绪（省掉首帧前的串行 IO），
/// 又不会因为 controller 自己再 load 一次而多开一次查询。
/// 测试里不注入它，controller 会走自己的 load()。
final settingsBootstrapProvider = Provider<Future<AppSettings>?>((ref) => null);

/// 带超时、且**会取消定时器**的等待。
///
/// 不用 Future.timeout：它内部起的 Timer 在 Future 先完成时不会取消，
/// 组件销毁后仍悬着，widget 测试会直接报 "A Timer is still pending"。
Future<T> _withTimeout<T>(Future<T> future, Duration limit, String message) {
  final completer = Completer<T>();
  final timer = Timer(limit, () {
    if (!completer.isCompleted) {
      completer.completeError(TimeoutException(message, limit));
    }
  });
  future.then(
    (value) {
      timer.cancel();
      if (!completer.isCompleted) completer.complete(value);
    },
    onError: (Object e, StackTrace s) {
      timer.cancel();
      if (!completer.isCompleted) completer.completeError(e, s);
    },
  );
  return completer.future;
}

final settingsProvider = AsyncNotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

/// “选项随机”开关：默认开、跨重启记住，练习页与复习共用。
final optionShuffleStoreProvider = Provider<OptionShuffleStore>(
  (ref) => DriftOptionShuffleStore(ref.watch(databaseProvider)),
);

class OptionShuffleController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.read(optionShuffleStoreProvider).load();

  Future<void> setEnabled(bool value) async {
    final previous = state.valueOrNull ?? true;
    state = AsyncValue.data(value);
    try {
      await ref.read(optionShuffleStoreProvider).save(value);
    } catch (_) {
      state = AsyncValue.data(previous);
      rethrow;
    }
  }
}

final optionShuffleProvider =
    AsyncNotifierProvider<OptionShuffleController, bool>(
      OptionShuffleController.new,
    );

class DecksController extends AsyncNotifier<List<Deck>> {
  @override
  Future<List<Deck>> build() => ref.watch(deckRepositoryProvider).listDecks();

  /// [parentId] 非空即建子科目（v3.3 契约 §2.13，限 2 层）。
  Future<Deck> create(String name, {int? parentId}) async {
    final deck = await ref
        .read(deckRepositoryProvider)
        .createDeck(name, parentId: parentId);
    await refresh();
    // 子科目失去了「根」身份，当前选中的父科目路径可能变了，让长出子级的
    // 那棵树重新算一次（currentDeckProvider 自己会 watch decksProvider）。
    return deck;
  }

  Future<void> refresh() async {
    state = AsyncValue.data(await ref.read(deckRepositoryProvider).listDecks());
  }

  Future<void> updateConfig(int deckId, DeckConfig config) async {
    await ref.read(deckRepositoryProvider).updateConfig(deckId, config);
    await refresh();
  }

  Future<void> rename(int deckId, String name) async {
    await ref.read(deckRepositoryProvider).renameDeck(deckId, name);
    await refresh();
  }

  /// 移动到 [newParentId]（null = 移回顶层）。返回是否真的变了。
  Future<bool> move(int deckId, int? newParentId) async {
    final moved = await ref
        .read(deckRepositoryProvider)
        .moveDeck(deckId, newParentId);
    if (moved) await refresh();
    return moved;
  }

  /// 软删除；父科目连带子科目。返回一并删掉的子科目数。
  Future<int> archive(int deckId) async {
    final removedChildren = await ref
        .read(deckRepositoryProvider)
        .archiveDeck(deckId);
    await refresh();
    return removedChildren;
  }
}

final decksProvider = AsyncNotifierProvider<DecksController, List<Deck>>(
  DecksController.new,
);

/// 科目树（v3.3）：页面按它画层级、算子树取卡范围。
final deckTreeProvider = Provider<DeckTree>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull;
  return decks == null ? DeckTree.empty : DeckTree.of(decks);
});

/// 当前科目 = 当前 Deck（§5.9）。
///
/// v3.3：**原样返回**选中的那个科目，不做「有子就返回父」的改写——
/// 取卡范围（含子科目）另由 cardScopeIdsProvider 表达。
/// 当前科目被删/不在表里时回退到第一个根科目，而不是列表第一项
/// （列表第一项可能是子科目，那样顶栏会显示「英语 › 语法」却没进过父级）。
final currentDeckProvider = Provider<Deck?>((ref) {
  final tree = ref.watch(deckTreeProvider);
  if (tree.decks.isEmpty) return null;
  final settings = ref.watch(settingsProvider).valueOrNull;
  final id = settings?.currentDeckId;
  final picked = tree.byId(id);
  if (picked != null) return picked;
  final firstRoot = tree.roots.firstOrNull;
  return firstRoot ?? tree.decks.first;
});

/// 当前取卡范围（v3.3 契约 §2.13 决策 A 第 1 条）：
/// 选中父科目时，子科目的卡一起进来。
///
/// 全部调用方只认这一个口径——预览、卡库、统计、今日进度都一样，
/// 否则「科目页说有 30 张、卡库只列 12 张」这种对不上就会出现。
final cardScopeIdsProvider = Provider<List<int>>((ref) {
  final deck = ref.watch(currentDeckProvider);
  if (deck == null) return const [];
  return ref.watch(deckTreeProvider).subtreeIds(deck.id);
});
