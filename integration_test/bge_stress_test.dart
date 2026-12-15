// 压测：批量卡片下的向量补齐耗时与召回延迟。
//
// 运行：flutter test integration_test/bge_stress_test.dart -d <deviceId>
// 目的：给出"每千张卡要多久"的真实数字，而不是按单条推理乘出来猜。
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:paper_space/core/db/database.dart';
import 'package:paper_space/features/ai/embedding_index.dart';
import 'package:paper_space/features/ai/vector_recall.dart';

/// 造有意义的卡片文本：重复同一句会让相似度失去区分度，压测就没意义了。
const _topics = [
  ('线粒体', '细胞的能量工厂，负责产生 ATP'),
  ('欧姆定律', '电压等于电流乘以电阻'),
  ('间隔重复', '逐渐拉长复习间隔来提高长期记忆保持率'),
  ('光合作用', '把光能转化为化学能储存在葡萄糖中'),
  ('垃圾回收', '自动释放不再被引用的对象所占用的内存'),
  ('牛顿第二定律', '物体的加速度与合外力成正比与质量成反比'),
  ('质数', '只能被 1 和自身整除的大于 1 的自然数'),
  ('熵', '系统无序程度的度量，总是趋于增加'),
  ('费马小定理', '若 p 是质数且 a 不被 p 整除则 a 的 p-1 次方模 p 余 1'),
  ('贝叶斯定理', '后验概率正比于先验概率乘以似然'),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('1000 张卡的补齐与召回', (tester) async {
    final db = AppDatabase.inMemory();
    final ms = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.decks).insert(
      DecksCompanion.insert(id: const Value(1), name: '压测', createdAt: ms),
    );

    const n = 1000;
    final swInsert = Stopwatch()..start();
    await db.transaction(() async {
      for (var i = 0; i < n; i++) {
        final t = _topics[i % _topics.length];
        final noteId = await db.into(db.notes).insert(
          NotesCompanion.insert(
            deckId: 1,
            modelType: 'basic',
            fieldsJson:
                '{"front":"${t.$1}（第 $i 张）","back":"${t.$2}"}',
            source: 'stress',
            createdAt: ms,
            updatedAt: ms,
          ),
        );
        await db.into(db.cards).insert(
          CardsCompanion.insert(
            noteId: noteId,
            deckId: 1,
            ord: 0,
            state: 0,
            due: ms,
          ),
        );
      }
    });
    swInsert.stop();

    final indexer = EmbeddingIndexer(db);
    expect(await indexer.pendingCount(), n);

    // 首个 500 张单独计时，看得出耗时是否线性。
    final sw1 = Stopwatch()..start();
    final first = await indexer.syncPending(maxCards: 500);
    sw1.stop();
    // ignore: avoid_print
    print('[STRESS] insert=$n=${swInsert.elapsedMilliseconds}ms');
    // ignore: avoid_print
    print('[STRESS] sync_$first=${sw1.elapsedMilliseconds}ms '
        '(${(sw1.elapsedMilliseconds / first).toStringAsFixed(1)}ms/张)');

    final sw2 = Stopwatch()..start();
    final rest = await indexer.syncPending();
    sw2.stop();
    // ignore: avoid_print
    print('[STRESS] sync_$rest=${sw2.elapsedMilliseconds}ms '
        '(${(sw2.elapsedMilliseconds / rest).toStringAsFixed(1)}ms/张)');
    expect(await indexer.pendingCount(), 0);

    // 召回延迟：1000 张卡的暴力扫描有多慢。
    final recall = VectorRecall(db);
    final swR = Stopwatch()..start();
    var hits = 0;
    for (var i = 0; i < 20; i++) {
      final r = await recall.topK(deckId: 1, query: '细胞靠什么供能', k: 5);
      hits += r.length;
    }
    swR.stop();
    // ignore: avoid_print
    print('[STRESS] recall_20x=${swR.elapsedMilliseconds}ms '
        '(${(swR.elapsedMilliseconds / 20).toStringAsFixed(1)}ms/次) hits=$hits');

    // 库体积：1000 条 2048B 向量约 2MB。
    final size = await db
        .customSelect('SELECT SUM(length(embedding)) AS n FROM cards')
        .getSingle();
    final bytes = size.read<int?>('n') ?? 0;
    // ignore: avoid_print
    print('[STRESS] embedding_bytes=$bytes (${(bytes / 1024 / 1024).toStringAsFixed(2)}MB)');

    await db.close();
  }, timeout: const Timeout(Duration(minutes: 20)));
}
