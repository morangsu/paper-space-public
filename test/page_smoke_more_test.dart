import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 页面级冒烟测试扩展（优化清单 P1-5）。
///
/// v3.8 的 `page_smoke_test.dart` 覆盖总览/复习/卡库三页；这里补上
/// 设置、统计、编辑器、AI 四页，另加 1.3× / 1.5× 系统字号整页冒烟。
/// 断言与前一组一致：真实视口下无 RenderFlex overflow。
/// 不做 golden（字体渲染跨平台不稳，维护成本高）。
void main() {
  const viewports = <String, Size>{
    '360x800': Size(360, 800),
    '412x915': Size(412, 915),
  };

  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deckId = await db.into(db.decks).insert(
      DecksCompanion.insert(
        name: '冒烟科目',
        createdAt: now,
        configJson: const Value('{"new_per_day":20,"review_per_day":200,"session_cap":20}'),
      ),
    );
    for (var i = 0; i < 3; i++) {
      final noteId = await db.into(db.notes).insert(
        NotesCompanion.insert(
          deckId: deckId,
          modelType: 'basic',
          fieldsJson: '{"front":"问题 $i","back":"答案 $i"}',
          source: 'test',
          createdAt: now,
          updatedAt: now,
          uid: Value('smoke-$i'),
        ),
      );
      await db.into(db.cards).insert(
        CardsCompanion.insert(
          noteId: noteId,
          deckId: deckId,
          ord: 0,
          state: 0,
          due: now,
        ),
      );
    }
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'),
    );
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'onboarding_done', value: 'true'),
    );
    return db;
  }

  Future<void> boot(WidgetTester tester, Size size, {double fontScale = 1.0}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (fontScale != 1.0) {
      // 系统字号在启动前就设好，模拟真实的文字放大环境；
      // 启动后再改会触发「设置变化的瞬间」的过渡态，测到的不是稳定布局。
      tester.platformDispatcher.textScaleFactorTestValue = fontScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    final db = await seedDb();
    addTearDown(() async => db.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  void expectNoOverflow(WidgetTester tester) {
    final error = tester.takeException();
    expect(
      error,
      isNull,
      reason: '页面在真实视口下不应抛出 layout overflow：$error',
    );
  }

  Future<void> open(WidgetTester tester, String path) async {
    appRouter.go(path);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  const pages = <String, String>{
    '/settings': '设置',
    '/stats': '统计',
    '/editor': '新建卡片',
    '/ai': 'AI',
  };

  // 新增四页 × 两个手机视口（普通字号）。
  for (final entry in viewports.entries) {
    final label = entry.key;
    final size = entry.value;
    for (final page in pages.entries) {
      testWidgets('[$label] ${page.value} 页渲染无溢出', (tester) async {
        await boot(tester, size);
        await open(tester, page.key);
        expectNoOverflow(tester);
        expect(
          find.textContaining(page.value).evaluate().isNotEmpty,
          isTrue,
          reason: '找不到页面标记文本「${page.value}」',
        );
      });
    }
  }

  // 大字号（1.3× / 1.5×）整页冒烟：总览/复习/卡库/AI/设置/统计/编辑器。
  // 曾经测出两处真实溢出（已修）：总览未来 7 天到期 Column 固定高度、
  // 复习页 PaperPill 科目名在 360 宽 + 1.5× 下撑破 Row。
  const largePages = <String, String>{
    '/overview': '总览',
    '/review': '复习',
    '/library': '卡库',
    '/ai': 'AI',
    '/settings': '设置',
    '/stats': '统计',
    '/editor': '新建卡片',
  };
  for (final scale in <double>[1.3, 1.5]) {
    for (final page in largePages.entries) {
      testWidgets('[360x800 ${scale}x] ${page.value} 页大字号无溢出', (tester) async {
        await boot(tester, const Size(360, 800), fontScale: scale);
        // 启动落在总览：先把启动这一帧的溢出也取掉。
        expectNoOverflow(tester);
        if (page.key != '/overview') {
          await open(tester, page.key);
          expectNoOverflow(tester);
        }
      });
    }
  }
}
