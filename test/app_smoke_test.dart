import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

void main() {
  testWidgets('应用能启动并落在总览（v2 默认页）', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const PaperSpaceApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // 总览的数据来自 statsRepository（异步）；再等几帧让 FutureBuilder 落地。
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // v2：启动默认落在总览，不再是复习。
    expect(find.text('总览'), findsWidgets);
    // 阶段②：总览 8 块里的「今日进度」卡与「开始复习 / 今天没有到期卡片」二者之一必现。
    final hasProgress = find.text('今日进度').evaluate().isNotEmpty;
    final hasAction =
        find.textContaining('开始复习').evaluate().isNotEmpty ||
        find.text('今天没有到期卡片').evaluate().isNotEmpty;
    expect(hasProgress || hasAction, isTrue);
    expect(tester.takeException(), isNull);
  });
}
