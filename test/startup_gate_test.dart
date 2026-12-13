import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:paper_space/app/app.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/core/providers.dart';
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/settings/settings_repository.dart';

/// 首屏提速（阶段⑤）：runApp 早于设置就绪。
///
/// 关键约束是**顺序**：设置没到时不能建 router（首屏落点要靠它决定），
/// 但也绝不能"白屏等"——必须画与启动图同色的底，衔接才不闪。
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.inMemory());
  tearDown(() async => db.close());

  testWidgets('设置未就绪：只画同色底，不建 router', (tester) async {
    // 一个永不完成的 Future：模拟「还在读库」的那一帧。
    final pending = Completer<AppSettings>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          settingsBootstrapProvider.overrideWithValue(pending.future),
        ],
        child: const PaperSpaceApp(),
      ),
    );
    await tester.pump();

    // 没有任何页面渲染出来（router 还没建）。
    expect(find.byType(MaterialApp), findsNothing);
    // 但画了一整块底色，而不是空/黑屏。
    final box = tester.widget<ColoredBox>(find.byType(ColoredBox).first);
    expect(box.color, paperLight.bg);

    // 收尾：超时兜底会挂一个 8s 定时器（这正是它该做的事——Future 悬着时
    // 不能无限等）。测试里把这个 Future 完成掉，定时器随之取消，
    // 否则 widget 树销毁后会报 "A Timer is still pending"。
    pending.complete(const AppSettings());
    await tester.pump();
  });
}
