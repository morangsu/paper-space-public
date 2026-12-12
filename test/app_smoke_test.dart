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

    // v2：启动默认落在总览，不再是复习。
    expect(find.text('总览'), findsWidgets);
    expect(find.text('今天要做什么，一眼看到'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
