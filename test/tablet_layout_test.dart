import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/paper_widgets.dart';
import 'package:paper_space/features/review/review_stage.dart';

/// 平板/宽屏布局回归（v3.10 补）。
///
/// 为什么单独一个文件：`page_smoke_test.dart` 只覆盖手机竖屏，而
/// v3.9 的断点（640 rail / 1024 侧栏）**一次都没在真实宽屏上跑过**。
/// 2026-12-14 拿真平板（DBY-W09，640×1024dp）一跑就抓到：
/// 收藏飘带与「自定义」筛选胶囊在宽屏下重叠——因为
/// `CardStageHeader.kRibbonReserve` 只进了「换不换行」的判断，
/// **没真的在布局里让位**；窄屏恰好靠折行躲开，宽屏不折就压上了。
void main() {
  /// 手机竖屏 + 平板竖/横 + 手机横屏（800 宽也会进 rail）。
  const viewports = <String, Size>{
    'phone-360': Size(360, 800),
    'phone-412': Size(412, 915),
    'phone-land-800': Size(800, 360),
    'tablet-port-640': Size(640, 1024),
    'tablet-land-1024': Size(1024, 640),
    'tablet-1280': Size(1280, 800),
  };

  Future<AppDatabase> seedDb() async {
    final db = AppDatabase.inMemory();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deckId = await db
        .into(db.decks)
        .insert(DecksCompanion.insert(
          name: '宽屏科目',
          createdAt: now,
          configJson:
              const Value('{"new_per_day":20,"review_per_day":200,"session_cap":20}'),
        ));
    for (var i = 0; i < 3; i++) {
      final noteId = await db.into(db.notes).insert(NotesCompanion.insert(
            deckId: deckId,
            modelType: 'basic',
            fieldsJson: '{"front":"「代代花」主治哪些病证？","back":"答案 $i"}',
            source: 'test',
            createdAt: now,
            updatedAt: now,
            uid: Value('wide-$i'),
          ));
      await db.into(db.cards).insert(CardsCompanion.insert(
            noteId: noteId,
            deckId: deckId,
            ord: 0,
            state: 0,
            due: now,
          ));
    }
    await db.into(db.appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: 'current_deck_id', value: '$deckId'));
    return db;
  }

  Future<void> boot(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = await seedDb();
    addTearDown(() async => db.close());

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const PaperSpaceApp(),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// 两个矩形是否真的相交（含 1px 容差）。
  bool overlaps(Rect a, Rect b) => a.overlaps(b.deflate(0.5));

  for (final entry in viewports.entries) {
    final label = entry.key;
    final size = entry.value;

    testWidgets('[$label] 复习页飘带不被筛选胶囊遮住', (tester) async {
      await boot(tester, size);
      appRouter.go('/review');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull);

      final ribbonFinder = find.byType(BookmarkRibbon);
      expect(ribbonFinder, findsOneWidget, reason: '复习页必须有收藏飘带');
      final ribbon = tester.getRect(ribbonFinder);

      // 所有筛选胶囊（卡型筛选条上的可点胶囊）。
      final chips = find.descendant(
        of: find.byType(Wrap),
        matching: find.byType(InkWell),
      );
      expect(chips, findsWidgets, reason: '复习页必须有卡型筛选胶囊');

      for (var i = 0; i < chips.evaluate().length; i++) {
        final chip = tester.getRect(chips.at(i));
        expect(
          overlaps(ribbon, chip),
          isFalse,
          reason: '飘带 $ribbon 与筛选胶囊 $chip 重叠'
              '（胶囊被压住既看不见也点不到）',
        );
      }
    });

    testWidgets('[$label] 复习卡片吃满可用高度，不空出底栏留白', (tester) async {
      await boot(tester, size);
      appRouter.go('/review');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull);

      final stage = find.byType(ReviewStage);
      expect(stage, findsOneWidget);

      // 宽屏没有悬浮底栏，navContentBottomInset 不应再额外加 74dp 底栏高度。
      // 实测（平板 1024×640）修复前卡片下沿止于 552、视口 640，白空 88dp。
      if (find.byType(NavigationBar).evaluate().isNotEmpty) return; // 手机端有底栏，跳过。
      final viewportH = tester.view.physicalSize.height /
          tester.view.devicePixelRatio;
      final stageRect = tester.getRect(stage);
      final gap = viewportH - stageRect.bottom;
      expect(gap, lessThan(40),
          reason: '宽屏卡片下沿 ${stageRect.bottom} 距视口底 ${gap}dp，'
              '说明把不存在的底栏高度也算进去了');
    });

    testWidgets('[$label] 复习页四档评分不压导航栏', (tester) async {
      await boot(tester, size);
      appRouter.go('/review');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull, reason: '不应有 layout overflow');

      final navBars = find.byType(NavigationBar);
      // 宽屏（rail / 侧栏）没有底部导航栏，这时底部按钮只需留在视口内。
      //
      // 注意 rail 与侧栏是两种实现：≥640 用 NavigationRail 控件，
      // ≥1024 换成自绘侧栏（Container + InkWell，没有 NavigationRail）。
      // 所以这里不能断言「必须有 NavigationRail」——那会把侧栏判成错误。
      if (navBars.evaluate().isEmpty) {
        final height =
            tester.view.physicalSize.height / tester.view.devicePixelRatio;
        for (final label in ['显示答案', '记得']) {
          final f = find.text(label);
          if (f.evaluate().isEmpty) continue;
          final r = tester.getRect(f.first);
          expect(r.bottom, lessThanOrEqualTo(height),
              reason: '「$label」下沿 ${r.bottom} 超出视口高度 $height');
        }
        return;
      }
      final navTop = tester.getRect(navBars.first).top;
      final answer = find.text('显示答案');
      if (answer.evaluate().isNotEmpty) {
        final rect = tester.getRect(answer.first);
        expect(rect.bottom, lessThanOrEqualTo(navTop),
            reason: '「显示答案」下沿 ${rect.bottom} 压到导航栏顶边 $navTop');
      }
      final grade = find.text('记得');
      if (grade.evaluate().isNotEmpty) {
        final rect = tester.getRect(grade.first);
        expect(rect.bottom, lessThanOrEqualTo(navTop),
            reason: '四档评分下沿 ${rect.bottom} 压到导航栏顶边 $navTop');
      }
    });
  }
}
