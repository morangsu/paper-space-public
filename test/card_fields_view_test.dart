import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:paper_space/core/theme/tokens.dart';
import 'package:paper_space/features/cards/card_fields_view.dart';
import 'package:paper_space/features/cards/media_store.dart';
import 'package:paper_space/features/cards/models.dart';
import 'package:paper_space/features/cards/templates.dart';

/// v3.1.1 契约 §2.10：含图渲染。
///
/// 三处（复习页 / 详情 / 卡库）共用 CardFieldsView，这里直接测它。
void main() {
  late Directory tmp;
  late MediaStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('card_fields');
    store = MediaStore(root: tmp);
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  const tpl = CardTemplate(
    id: 1,
    name: '图文',
    builtin: false,
    fields: [
      TemplateField(key: 'word', label: '单词'),
      TemplateField(key: 'pic', label: '配图', type: FieldType.image),
    ],
  );

  CardItem card({Map<String, String> values = const {}}) => CardItem(
    id: 1,
    noteId: 1,
    deckId: 1,
    ord: 0,
    modelType: NoteModelType.custom,
    front: '',
    back: '',
    tags: const [],
    state: CardState.newCard,
    stepIdx: 0,
    stability: 0,
    difficulty: 0,
    due: DateTime.now(),
    lastReview: null,
    reps: 0,
    lapses: 0,
    templateSnapshot: tpl,
    templateValues: values,
  );

  /// 等真实文件 IO 完成（测试里的 MediaStore / Image.file 都碰真磁盘）。
  ///
  /// testWidgets 默认跑在 FakeAsync 里：磁盘 Future 只有 runAsync 期间才会落地，
  /// 光 pump 再多次也只会看到 FutureBuilder 的 waiting 态。
  /// 也不能用 pumpAndSettle —— Image.file 解码像素的过程不会「静止」。
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  Widget wrap(Widget child) => MaterialApp(
    theme: buildPaperTheme(c: paperLight, brightness: Brightness.light),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  testWidgets('按模板顺序渲染文本 + 图片', (tester) async {
    // 造一张真图（1x1 PNG）。
    final src = File(p.join(tmp.path, 'x.png'));
    final ref = (await tester.runAsync(() async {
      await src.writeAsBytes(kTransparentImage);
      return store.import(src.path);
    }))!;

    await tester.pumpWidget(
      wrap(
        CardFieldsView(
          card: card(values: {'word': 'abate', 'pic': ref}),
          showAnswer: true,
          store: store,
        ),
      ),
    );
    await settle(tester);

    expect(find.text('abate'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  // 真磁盘的 Future 在 FakeAsync 里永远不完成（见 settle 的注释），
  // 失败态只测渲染分支，用不碰盘的假 store；
  // 真 resolve 对缺失文件的返回由下面那个普通 test 覆盖。
  testWidgets('图片缺失时显示加载失败态，不崩', (tester) async {
    await tester.pumpWidget(
      wrap(
        CardFieldsView(
          card: card(values: {'word': 'x', 'pic': 'media:not-there.png'}),
          showAnswer: true,
          store: _NullStore(),
        ),
      ),
    );
    await settle(tester);

    expect(find.textContaining('图片加载失败'), findsOneWidget);
  });

  testWidgets('空字段不渲染（不会留空白块）', (tester) async {
    await tester.pumpWidget(
      wrap(
        CardFieldsView(
          card: card(values: {'word': 'only'}),
          showAnswer: true,
          store: store,
        ),
      ),
    );
    await settle(tester);

    expect(find.text('only'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  test('resolve 对不存在的文件返回 null（真磁盘）', () async {
    expect(await store.resolve('media:not-there.png'), isNull);
    expect(await store.resolve('不是媒体引用'), isNull);
  });

  testWidgets('showFieldLabels 为 true 时显示字段名', (tester) async {
    await tester.pumpWidget(
      wrap(
        CardFieldsView(
          card: card(values: {'word': 'w'}),
          showAnswer: true,
          store: store,
          showFieldLabels: true,
        ),
      ),
    );
    await settle(tester);

    expect(find.text('单词'), findsOneWidget);
  });
}

/// 不碰磁盘的 store：只用于渲染分支测试。
class _NullStore extends MediaStore {
  _NullStore() : super(root: Directory.systemTemp);

  @override
  Future<File?> resolve(String value) async => null;
}

/// 最小合法 PNG（1×1 透明），避免依赖额外素材。
const kTransparentImage = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];