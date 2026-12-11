import 'package:flutter_test/flutter_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/settings/settings_repository.dart';

void main() {
  late AppDatabase db;
  late DriftSettingsRepository repo;

  setUp(() {
    db = AppDatabase.inMemory();
    repo = DriftSettingsRepository(db);
  });

  tearDown(() async => db.close());

  test('onboarding_done 默认未看，写入后持久化', () async {
    expect((await repo.load()).onboardingDone, isFalse);
    await repo.save(const AppSettings(onboardingDone: true));
    expect((await repo.load()).onboardingDone, isTrue);
  });

  test('保存其它设置不会把 onboarding_done 冲掉', () async {
    await repo.save(const AppSettings(onboardingDone: true));
    await repo.save(const AppSettings(onboardingDone: true, reducedMotion: true));
    final loaded = await repo.load();
    expect(loaded.onboardingDone, isTrue);
    expect(loaded.reducedMotion, isTrue);
  });
}