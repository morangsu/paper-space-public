import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

/// 页面级冒烟测试（v3.8 补）。
///
/// 为什么需要这一层：v3.8 两个真机 bug——「第 N / M 张」被悬浮导航栏压住、
/// 筛选条折成三行——**单测全都测不出来**，是在真机截图里肉眼发现的。
/// 原因是当时没有任何测试会「把整页放进一个真实尺寸的视口里渲染」。
///
/// 这里补的就是那层：给定手机视口，渲染真实 App，切到目标页，然后断言
///   1. 没有 RenderFlex overflow（这是真机上最难被用户接受的症状）
///   2. 关键元素真的落在可视区里（不是被底栏盖住）
///
/// 不做 golden：字体渲染跨平台不稳，维护成本远高于收益。
void main() {
  /// 两个常见手机视口：360×800（多数中端机逻辑尺寸）、412×915（Pixel 7 级）。
  const viewports = <String, Size>{
    '360x800': Size(360, 800),
    '412x915': Size(412, 915),
  };

  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deckId = await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            name: '冒烟科目',
            createdAt: now,
            configJson: const Value('{"new_per_day":20,"review_per_day":200,"session_cap":20}'),
          ),
        );
    for (var i = 0; i < 3; i++) {
      final noteId = await db
          .into(db.notes)
          .insert(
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
      await db
          .into(db.cards)
          .insert(
            CardsCompanion.insert(
              noteId: noteId,
              deckId: deckId,
              ord: 0,
              state: 0,
              due: now,
            ),
          );
    }
    await db
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: 'current_deck_id',
            value: '$deckId',
          ),
        );
    return db;
  }

  /// 渲染真实 App，用 router 直接落到目标路径。
  Future<void> boot(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = await seedDb();
    addTearDown(() async => db.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    // 设置异步加载 + 首屏取数，多推几帧让 FutureBuilder 落地。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// 断言当前页没有溢出异常。
  void expectNoOverflow(WidgetTester tester) {
    final error = tester.takeException();
    expect(
      error,
      isNull,
      reason: '页面在真实视口下不应抛出 layout overflow：$error',
    );
  }

  /// 断言某个元素完整落在**底部导航栏之上**。
  ///
  /// 只断言「在视口内」是不够的：v3.8 的真机 bug 是「第 N/M 张」被悬浮底栏
  /// 盖住——它仍在视口内、也不触发 overflow，但用户看不见。
  /// 所以这里必须真的算出底栏的顶边，再比较。
  void expectAboveNavBar(WidgetTester tester, Finder finder) {
    expect(finder, findsWidgets, reason: '找不到目标元素');
    final rect = tester.getRect(finder.first);

    // 底栏是 NavigationBar，外包 SafeArea + Padding(bottom:10)。
    final navBars = find.byType(NavigationBar);
    expect(navBars, findsWidgets, reason: '这一页应当有底部导航栏');
    final navTop = tester.getRect(navBars.first).top;

    expect(
      rect.bottom,
      lessThanOrEqualTo(navTop),
      reason: '元素下沿 ${rect.bottom} 压到了导航栏顶边 $navTop',
    );
  }

  for (final entry in viewports.entries) {
    final label = entry.key;
    final size = entry.value;

    testWidgets('[$label] 总览页渲染无溢出', (tester) async {
      await boot(tester, size);
      expectNoOverflow(tester);
      expect(find.text('总览'), findsWidgets);
    });

    testWidgets('[$label] 复习页渲染无溢出，底部按钮在视口内', (tester) async {
      await boot(tester, size);
      // 路由是全局 appRouter（不是 provider），直接切。
      appRouter.go('/review');
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expectNoOverflow(tester);
      // 「显示答案 / 选一个选项后评分」必现其一。
      final hasAnswer = find.text('显示答案').evaluate().isNotEmpty;
      final hasPick = find.textContaining('选一个选项').evaluate().isNotEmpty;
      final hasEmpty = find.textContaining('这一轮结束了').evaluate().isNotEmpty;
      expect(hasAnswer || hasPick || hasEmpty, isTrue,
          reason: '复习页必须落在「待答 / 待选 / 空态」三者之一');
      if (hasAnswer) {
        expectAboveNavBar(tester, find.text('显示答案'));
      }
    });

    testWidgets('[$label] 卡库页渲染无溢出', (tester) async {
      await boot(tester, size);
      appRouter.go('/library');
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expectNoOverflow(tester);
      expect(find.text('卡库'), findsWidgets);
    });
  }
}
