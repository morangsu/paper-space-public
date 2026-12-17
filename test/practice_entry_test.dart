import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paper_space/core/app_intents.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/app/app_router.dart';
import 'package:paper_space/features/practice/practice_import.dart';
import 'package:paper_space/features/practice/practice_models.dart';
import 'package:paper_space/features/practice/practice_page.dart';
import 'package:paper_space/features/practice/practice_store.dart';
import 'package:paper_space/features/review/session_page.dart';

PracticeData _data() => PracticeData.empty;

Widget _wrap(Widget child, MemoryPracticeStore store) => ProviderScope(
  overrides: [practiceStoreProvider.overrideWithValue(store)],
  child: MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: child,
  ),
);

const _sharedJson = '{"title":"分享题库","source":"分享","questions":[{"id":"q1","chapter":"第一章","type":"single","stem":"1+1=?","options":["1","2"],"answer":"B"}]}';

void main() {
  test('AppIntentPayload 解析原生 map', () {
    final file = AppIntentPayload.fromMap({
      'kind': 'share_file',
      'path': '/cache/shared.json',
      'name': '题库.json',
    });
    expect(file?.kind, 'share_file');
    expect(file?.path, '/cache/shared.json');
    expect(file?.name, '题库.json');
    final shortcut = AppIntentPayload.fromMap({
      'kind': 'shortcut',
      'target': 'practice_resume',
    });
    expect(shortcut?.target, 'practice_resume');
    expect(AppIntentPayload.fromMap(null), isNull);
    expect(AppIntentPayload.fromMap({'kind': ''}), isNull);
  });

  testWidgets('PracticePage 收到分享文本后自动打开导入预览并可导入', (tester) async {
    final store = MemoryPracticeStore(_data());
    await tester.pumpWidget(
      _wrap(
        const PracticePage(
          initialImport: PracticeImportSource.text(_sharedJson, displayName: '分享题库.json'),
        ),
        store,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('导入预览'), findsOneWidget);
    expect(find.text('导入 1 题'), findsOneWidget);
    await tester.tap(find.text('导入 1 题'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final data = await store.load();
    expect(data.banks, hasLength(1));
    expect(data.banks.single.title, '分享题库');
    expect(data.banks.single.questions.single.stem, '1+1=?');
  });

  testWidgets('复习结算页提供「去刷题」入口', (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
          home: const SessionPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('这一轮结束了'), findsOneWidget);
    expect(find.text('去刷题'), findsOneWidget);
  });

  testWidgets('appRouter.push /practice 带 extra 打开导入预览', (tester) async {
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase.inMemory();
    addTearDown(() async => db.close());
    final store = MemoryPracticeStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          practiceStoreProvider.overrideWithValue(store),
        ],
        child: const PaperSpaceApp(),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.go('/overview');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    appRouter.push(
      '/practice',
      extra: const PracticeImportSource.text(_sharedJson),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('导入预览'), findsOneWidget);
  });
}
