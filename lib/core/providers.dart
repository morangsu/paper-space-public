import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/ai/ai_config_store.dart';
import '../features/ai/ai_recall.dart';
import '../features/ai/ai_repository.dart';
import '../features/ai/ai_secret_store.dart';
import '../features/cards/card_history_repository.dart';
import '../features/cards/card_repository_impl.dart';
import '../features/cards/models.dart';
import '../features/decks/deck_repository_impl.dart';
import '../features/decks/models.dart';
import '../features/import/import_service.dart';
import '../features/review/review_repository.dart';
import '../features/review/review_repository_impl.dart';
import '../features/settings/export_service.dart';
import '../features/settings/restore_service.dart';
import '../features/settings/seed_service.dart';
import '../features/tags/tag_repository.dart';
import '../features/stats/stats_repository.dart';
import '../features/sync/sync_service.dart';
import '../features/sync/sync_settings.dart';
import '../features/trash/trash_repository.dart';
import '../features/settings/settings_repository.dart';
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

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => DriftSettingsRepository(ref.watch(databaseProvider)),
);

final seedServiceProvider = Provider<SeedService>(
  (ref) => SeedService(ref.watch(databaseProvider)),
);

final exportServiceProvider = Provider<ExportService>(
  (ref) => ExportService(ref.watch(databaseProvider)),
);

final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(ref.watch(databaseProvider)),
);

final trashRepositoryProvider = Provider<TrashRepository>(
  (ref) => DriftTrashRepository(ref.watch(databaseProvider)),
);

final restoreServiceProvider = Provider<RestoreService>(
  (ref) => RestoreService(ref.watch(databaseProvider)),
);

final tagRepositoryProvider = Provider<TagRepository>(
  (ref) => DriftTagRepository(ref.watch(databaseProvider)),
);

final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => DriftStatsRepository(ref.watch(databaseProvider)),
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

/// 本地检索召回（ADR-001 B）：关键词 + 标签，不发网络。
final aiRecallServiceProvider = Provider<AiRecallService>(
  (ref) => AiRecallService(ref.watch(cardRepositoryProvider)),
);

final syncSettingsRepositoryProvider = Provider<SyncSettingsRepository>(
  (ref) => SyncSettingsRepository(ref.watch(databaseProvider)),
);

final syncServiceProvider = Provider<SyncService>(
  (ref) => SyncService(ref.watch(databaseProvider)),
);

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
    if (bootstrap != null) return bootstrap;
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

final settingsProvider = AsyncNotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

class DecksController extends AsyncNotifier<List<Deck>> {
  @override
  Future<List<Deck>> build() => ref.watch(deckRepositoryProvider).listDecks();

  Future<Deck> create(String name) async {
    final deck = await ref.read(deckRepositoryProvider).createDeck(name);
    await refresh();
    return deck;
  }

  Future<void> refresh() async {
    state = AsyncValue.data(await ref.read(deckRepositoryProvider).listDecks());
  }

  Future<void> updateConfig(int deckId, DeckConfig config) async {
    await ref.read(deckRepositoryProvider).updateConfig(deckId, config);
    await refresh();
  }
}

final decksProvider = AsyncNotifierProvider<DecksController, List<Deck>>(
  DecksController.new,
);

/// 当前科目 = 当前 Deck（§5.9）。
final currentDeckProvider = Provider<Deck?>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  if (decks.isEmpty) return null;
  final settings = ref.watch(settingsProvider).valueOrNull;
  final id = settings?.currentDeckId;
  if (id == null) return decks.first;
  return decks.firstWhere((deck) => deck.id == id, orElse: () => decks.first);
});
