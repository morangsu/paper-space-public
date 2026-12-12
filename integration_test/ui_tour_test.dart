import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 真机视觉巡检（附录 K）：在设备里 pump 真实 App，用 router 直接换页并逐页截图。
///
/// 这台 vivo 禁了 adb 注入点击（系统 app 能收、Flutter 窗口收不到），
/// 所以截图走 App 内 WidgetTester：换页用 go_router，交互用 tester.tap。
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> seed(
    AppDatabase db, {
    String theme = 'light',
    double fontScale = 1.0,
  }) async {
    final now = DateTime.now().toUtc();
    final deckId = await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            name: '日语 N2',
            configJson: const Value(
              '{"desired_retention":0.9,"new_per_day":20,"review_per_day":200,"session_cap":20}',
            ),
            createdAt: 1,
          ),
        );
    final rows = <(String, String)>[
      ('「取り寄せる」是什么意思？', '订购、让人送来'),
      ('「見積もり」是什么意思？', '估价单'),
      ('「打ち合わせ」是什么意思？', '碰头商量'),
    ];
    for (var i = 0; i < rows.length; i++) {
      final noteId = await db
          .into(db.notes)
          .insert(
            NotesCompanion.insert(
              deckId: deckId,
              modelType: 'basic',
              fieldsJson: jsonEncode({'front': rows[i].$1, 'back': rows[i].$2}),
              tagsJson: Value(jsonEncode(['N2', '动词'])),
              source: 'tour',
              createdAt: 1,
              updatedAt: 1,
            ),
          );
      await db
          .into(db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: i,
              state: 2,
              due: now
                  .subtract(const Duration(hours: 1))
                  .millisecondsSinceEpoch,
              stability: const Value(5),
              difficulty: const Value(5),
              reps: const Value(3),
            ),
          );
    }
    for (final entry in {
      'theme_mode': theme,
      'font_scale': '$fontScale',
      'current_deck_id': '$deckId',
    }.entries) {
      await db.customStatement(
        'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
        [entry.key, entry.value],
      );
    }
  }

  Future<void> shot(String name) => binding.takeScreenshot(name);

  Future<void> boot(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    // appRouter 是全局单例，上一个用例可能停在别的路由；每次巡检都从复习页开始。
    appRouter.go('/review');
    // 复习页要等取卡事务 + FutureBuilder；加载中的 spinner 会让 tap 找不到按钮。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> go(WidgetTester tester, String location) async {
    appRouter.go(location);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  testWidgets('真机巡检：浅色主流程', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    await seed(db);
    await boot(tester, db);

    await go(tester, '/overview');
    await shot('00-overview');

    await go(tester, '/review');
    await shot('01-review-front');
    await tester.tap(find.text('显示答案').first);
    await tester.pump(const Duration(milliseconds: 400));
    await shot('02-review-back');
    await tester.tap(find.text('良好').first);
    await tester.pump(const Duration(milliseconds: 500));
    await shot('03-review-next');

    await go(tester, '/library');
    await shot('04-library');

    await go(tester, '/ai');
    await shot('04b-ai');

    await go(tester, '/stats');
    await shot('05-stats');

    await go(tester, '/tags');
    await shot('06-tags');

    await go(tester, '/sync');
    await shot('07-sync');

    await go(tester, '/error?message=磁盘空间不足&detail=保存失败，草稿已保留。&retry=/review');
    await shot('08-error');

    await go(tester, '/settings/about');
    await shot('09-about');
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('真机巡检：深色 + 1.3 倍字号', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    await seed(db, theme: 'dark', fontScale: 1.3);
    await boot(tester, db);

    await shot('10-dark-review');
    if (find.text('显示答案').evaluate().isNotEmpty) {
      await tester.tap(find.text('显示答案').first);
      await tester.pump(const Duration(milliseconds: 400));
      await shot('11-dark-back');
    }
    await go(tester, '/library');
    await shot('12-dark-library');
    await go(tester, '/stats');
    await shot('13-dark-stats');
    await go(tester, '/sync');
    await shot('14-dark-sync');
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('断点巡检：宽屏全页面', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    await seed(db);
    await boot(tester, db);

    final deck = (await db.select(db.decks).get()).first;
    final card = (await db.select(db.cards).get()).first;
    final pages = <(String, String)>[
      ('20-wide-settings', '/settings'),
      ('21-wide-decks', '/decks'),
      ('22-wide-deck-detail', '/deck/${deck.id}'),
      ('23-wide-deck-settings', '/deck/${deck.id}/settings'),
      ('24-wide-card-detail', '/card/${card.id}'),
      ('25-wide-card-history', '/card/${card.id}/history'),
      ('26-wide-import', '/import'),
      ('27-wide-trash', '/trash'),
      ('28-wide-editor', '/editor'),
      ('29-wide-tags', '/tags'),
    ];
    for (final page in pages) {
      await go(tester, page.$2);
      await shot(page.$1);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
