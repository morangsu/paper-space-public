import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import 'bge_embedder.dart';

/// 开发用：在真机上量 bge 推理耗时与语义召回质量。
///
/// 只在 debug 构建可见（通过 /ai/bge-bench 进入），**不进正式用户路径**。
class BgeBenchPage extends ConsumerStatefulWidget {
  const BgeBenchPage({super.key});

  @override
  ConsumerState<BgeBenchPage> createState() => _BgeBenchPageState();
}

class _BgeBenchPageState extends ConsumerState<BgeBenchPage> {
  final _log = <String>[];
  bool _running = false;

  static const _cards = [
    '线粒体是细胞的能量工厂，负责产生 ATP',
    '间隔重复通过逐渐拉长复习间隔来提高长期记忆保持率',
    '垃圾回收机制自动释放不再被引用的对象所占用的内存',
    '欧姆定律说明电压等于电流乘以电阻',
    '光合作用把光能转化为化学能储存在葡萄糖中',
  ];

  static const _queries = [
    ('细胞的能量从哪里来', 0),
    ('怎么安排复习时间才能记得久', 1),
    ('程序怎么自动清理内存', 2),
    ('电压和电流有什么关系', 3),
    ('植物怎么把阳光变成养分', 4),
    ('细胞的供能结构是哪个', 0),
  ];

  void _lines(List<String> added) {
    if (!mounted) return;
    setState(() => _log.addAll(added));
  }

  static String _ms(int us) => (us / 1000).toStringAsFixed(2);

  Future<void> _run() async {
    if (_running) return;
    setState(() {
      _running = true;
      _log.clear();
    });
    try {
      _lines(['加载模型…']);
      final sw = Stopwatch()..start();
      final embedder = await BgeEmbedder.instance();
      _lines(['模型就绪 +$sw.elapsedMillisecondsms']);

      const sample = '线粒体是细胞的能量工厂';
      for (var i = 0; i < 3; i++) {
        await embedder.embed(sample);
      }
      final times = <int>[];
      for (var i = 0; i < 10; i++) {
        final t = Stopwatch()..start();
        await embedder.embed(sample);
        times.add(t.elapsedMicroseconds);
      }
      times.sort();
      _lines([
        '单条推理（13 字）: 中位 ${_ms(times[5])}ms · '
            '最快 ${_ms(times.first)}ms · 最慢 ${_ms(times.last)}ms',
      ]);

      final swBatch = Stopwatch()..start();
      final cardVecs = <Float32List>[];
      for (final c in _cards) {
        cardVecs.add(await embedder.embed(c));
      }
      _lines([
        '向量化 $_cards.length 张卡: $swBatch.elapsedMillisecondsms',
        '',
        '语义召回：',
      ]);

      var ok = 0;
      for (final (q, expect) in _queries) {
        final qv = await embedder.embed(q);
        var best = -1;
        var bestSim = -2.0;
        for (var i = 0; i < cardVecs.length; i++) {
          final sim = cosine(qv, cardVecs[i]);
          if (sim > bestSim) {
            bestSim = sim;
            best = i;
          }
        }
        final hit = best == expect;
        if (hit) ok++;
        final mark = hit ? 'OK  ' : 'MISS';
        final tail = hit ? '' : '  应为 #$expect';
        _lines(['$mark$q → #$best (${bestSim.toStringAsFixed(3)})$tail']);
      }
      _lines(['', '命中 $ok/$_queries.length']);
    } catch (e) {
      _lines(['失败: $e']);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              children: [
                PageHeader(
                  title: '本地向量自检',
                  subtitle: 'bge-small-zh int8 · 设置→关于 连点版本号 5 次',
                  showBack: true,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _running ? null : _run,
                      child: Text(_running ? '跑着…' : '开始测量'),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ContentWidth(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: [
                        for (final line in _log)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              line,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: line.startsWith('MISS')
                                    ? t.colors.danger
                                    : t.colors.text2,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
