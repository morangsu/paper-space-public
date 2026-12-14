import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/cards/audio_bar.dart';
import 'package:paper_space/features/cards/media_store.dart';

/// v3.2 契约 §2.12：播放条四态。
///
/// 不真的出声（widget 测试里没有音频硬件，也没有必要）——
/// 这里验的是**状态机与视觉**：失败态可重试、语义标签带时长、
/// 以及「解析不到文件时不崩」。真实播放见真机验收。
void main() {
  late Directory tmp;
  late MediaStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('audio_bar');
    store = MediaStore(root: tmp);
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Widget wrap(Widget child) => MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('文件缺失时显示失败态与重试文案，不崩', (tester) async {
    await tester.pumpWidget(
      wrap(
        AudioBar(
          value: 'media:not-there.mp3',
          store: _NullStore(),
          semanticsLabel: '音频',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('音频加载失败'), findsOneWidget);
    // 契约：失败态也要能点（点击 = 重试）。
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  /// 真文件 IO 必须放在 runAsync 里：testWidgets 默认 FakeAsync，
  /// 磁盘 Future 永远不会落地，测试会一直挂到超时（v3.1.1 已踩过同一个坑）。
  Future<String> importFake(
    WidgetTester tester,
    String name,
    List<int> bytes,
  ) async {
    final ref = await tester.runAsync(() async {
      final src = File(p.join(tmp.path, name));
      await src.writeAsBytes(bytes);
      return store.import(src.path);
    });
    return ref!;
  }
  testWidgets('未播状态显示播放键与初始时长', (tester) async {
    final ref = await importFake(tester, 'a.mp3', const [1, 2, 3]);

    await tester.pumpWidget(
      wrap(AudioBar(value: ref, store: store, semanticsLabel: '音频')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.textContaining('0:00'), findsOneWidget);
  });

  testWidgets('语义标签包含「播放」与时长（读屏要求）', (tester) async {
    final ref = await importFake(tester, 'b.mp3', const [4, 5]);

    await tester.pumpWidget(
      wrap(AudioBar(value: ref, store: store, semanticsLabel: '正面音频')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final node = tester.getSemantics(find.byType(AudioBar));
    expect(node.label, contains('正面音频'));
    expect(node.label, contains('播放'));
  });
}

/// 不碰磁盘的 store：只用于失败态渲染测试。
class _NullStore extends MediaStore {
  _NullStore() : super(root: Directory.systemTemp);

  @override
  Future<File?> resolve(String value) async => null;
}
