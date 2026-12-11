import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';

void main() {
  testWidgets('应用能启动并显示复习页空态', (tester) async {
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

    expect(find.text('今日队列已清空'), findsWidgets);
    expect(find.text('复习'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
