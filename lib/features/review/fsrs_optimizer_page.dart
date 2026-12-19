import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';
import '../decks/deck_tree.dart';
import '../decks/models.dart';
import 'fsrs_optimizer.dart';
import 'fsrs_parameters.dart';

/// FSRS 参数优化实验页：只读分析本牌组（含子科目）的复习日志，
/// 展示数据量、训练前后 log loss 与间隔预览，仅在达到门槛且用户确认后写入牌组配置。
class FsrsOptimizerPage extends ConsumerStatefulWidget {
  const FsrsOptimizerPage({
    super.key,
    required this.deckId,
    this.initialConfig,
  });

  final int deckId;

  /// 从学习参数页带入的当前（可能未保存的）配置；为空时读取牌组已保存配置。
  final DeckConfig? initialConfig;

  @override
  ConsumerState<FsrsOptimizerPage> createState() => _FsrsOptimizerPageState();
}

class _FsrsOptimizerPageState extends ConsumerState<FsrsOptimizerPage> {
  bool _loading = true;
  bool _applying = false;
  String? _error;
  Deck? _deck;
  DeckConfig? _config;
  FsrsOptimizerAnalysis? _analysis;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final decks = await ref.read(decksProvider.future);
      final deck = decks.where((d) => d.id == widget.deckId).firstOrNull;
      if (deck == null) throw StateError('科目不存在或已删除');
      final config = widget.initialConfig ?? deck.config;
      final scopeIds = DeckTree.of(decks).subtreeIds(deck.id);
      final analysis = await ref
          .read(fsrsOptimizerGatewayProvider)
          .analyze(deckId: deck.id, scopeIds: scopeIds, config: config);
      if (!mounted) return;
      setState(() {
        _deck = deck;
        _config = config;
        _analysis = analysis;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _apply() async {
    final analysis = _analysis;
    final deck = _deck;
    final config = _config;
    if (analysis == null ||
        deck == null ||
        config == null ||
        !analysis.canApply ||
        _applying) {
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('应用训练参数？'),
        content: Text(
          '将把 21 个训练权重写入「${deck.name}」并立即生效（含子科目）。'
          '可在学习参数页恢复默认权重，应用后也可撤销上次应用。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const ValueKey('fsrs-confirm-apply'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认应用'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _applying = true);
    try {
      final updated = config.copyWith(
        fsrsParameters: analysis.trainedParameters,
      );
      await ref.read(decksProvider.notifier).updateConfig(deck.id, updated);
      if (!mounted) return;
      setState(() {
        _applying = false;
        _config = updated;
      });
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _applying = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('应用失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: PaperNoise()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'FSRS 参数优化',
                  subtitle: '实验性 · 只读分析后确认应用',
                  showBack: true,
                ),
                Expanded(child: _buildBody(context, t)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, PaperTheme t) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: PaperCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const ValueKey('fsrs-retry'),
                  onPressed: _load,
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final analysis = _analysis!;
    final deck = _deck!;
    return ListView(
      padding: contentPadding(context, bottom: 32),
      children: [
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(deck.name, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                '当前参数：${analysis.currentIsCustom ? '自定义 21 个权重' : '默认权重（fsrs 2.0.1）'}',
                style: TextStyle(fontSize: 12, color: t.colors.hint),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatBlock(
                      value: '${analysis.logCount}',
                      label: '有效日志',
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${analysis.cardCount}',
                      label: '涉及卡片',
                    ),
                  ),
                  Expanded(
                    child: StatBlock(
                      value: '${analysis.itemCount}',
                      label: '训练样本',
                      color: analysis.itemCount >= fsrsOptimizerMinimumItems
                          ? t.colors.accentStrong
                          : t.colors.warning,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                key: const ValueKey('fsrs-optimizer-status'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: switch (analysis.status) {
                    FsrsOptimizerStatus.improved => t.colors.success.withValues(
                      alpha: 0.10,
                    ),
                    FsrsOptimizerStatus.noImprovement =>
                      t.colors.danger.withValues(alpha: 0.08),
                    FsrsOptimizerStatus.insufficient =>
                      t.colors.warning.withValues(alpha: 0.10),
                  },
                  borderRadius: BorderRadius.circular(t.radii.md),
                ),
                child: Text(
                  analysis.message,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: switch (analysis.status) {
                      FsrsOptimizerStatus.improved => t.colors.success,
                      FsrsOptimizerStatus.noImprovement => t.colors.danger,
                      FsrsOptimizerStatus.insufficient => t.colors.text2,
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '门槛：至少 $fsrsOptimizerMinimumItems 个训练样本，且训练后 log loss '
                '至少降低 $fsrsOptimizerMinimumLogLossImprovement；未达门槛只展示，不可应用。'
                '${analysis.trainMs != null ? ' 训练耗时 ${analysis.trainMs} ms。' : ''}',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: t.colors.hint,
                ),
              ),
            ],
          ),
        ),
        if (analysis.currentLogLoss != null ||
            analysis.trainedLogLoss != null) ...[
          const SizedBox(height: 12),
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '评估（同一训练样本上的 log loss；越低越好）',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 8),
                _metricRow(
                  t,
                  '当前参数',
                  analysis.currentLogLoss,
                  analysis.currentRmseBins,
                ),
                if (analysis.trainedLogLoss != null) ...[
                  const SizedBox(height: 4),
                  _metricRow(
                    t,
                    '训练后',
                    analysis.trainedLogLoss,
                    analysis.trainedRmseBins,
                  ),
                ],
                if (analysis.improvement != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'log loss 降低：${analysis.improvement!.toStringAsFixed(4)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color:
                          analysis.improvement! >=
                              fsrsOptimizerMinimumLogLossImprovement
                          ? t.colors.success
                          : t.colors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (analysis.trainedParameters != null) ...[
          const SizedBox(height: 12),
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '训练参数（21 个）',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  encodeFsrsParameters(analysis.trainedParameters!),
                  key: const ValueKey('fsrs-trained-params'),
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: t.colors.text2,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (analysis.preview.isNotEmpty) ...[
          const SizedBox(height: 12),
          PaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '间隔预览（已复习卡片：S=7 天、D=5、按时复习）',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: t.colors.text2,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        '评分',
                        style: TextStyle(fontSize: 11, color: t.colors.hint),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        '当前参数',
                        style: TextStyle(fontSize: 11, color: t.colors.hint),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        '训练后',
                        style: TextStyle(fontSize: 11, color: t.colors.hint),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final row in analysis.preview)
                  Padding(
                    key: ValueKey('fsrs-preview-${row.label}'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(
                            row.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            _formatDuration(row.current),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            row.trained == null
                                ? '—'
                                : _formatDuration(row.trained!),
                            style: TextStyle(
                              fontSize: 12,
                              color: row.trained == row.current
                                  ? t.colors.text2
                                  : t.colors.accentStrong,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const ValueKey('fsrs-apply-button'),
          onPressed: analysis.canApply && !_applying ? _apply : null,
          icon: const Icon(Icons.check_circle_outline),
          label: Text(_applying ? '应用中…' : '应用训练参数'),
        ),
        const SizedBox(height: 6),
        Text(
          '应用会写入本牌组配置（含子科目）并立即生效；可在学习参数页恢复默认，'
          '应用后返回学习参数页可撤销上次应用。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, height: 1.6, color: t.colors.hint),
        ),
      ],
    );
  }

  Widget _metricRow(
    PaperTheme t,
    String label,
    double? logLoss,
    double? rmseBins,
  ) => Row(
    children: [
      Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
      Text(
        'log loss ${logLoss == null ? '—' : logLoss.toStringAsFixed(4)}'
        ' · RMSE ${rmseBins == null ? '—' : rmseBins.toStringAsFixed(4)}',
        style: TextStyle(fontSize: 12, color: t.colors.text2),
      ),
    ],
  );

  String _formatDuration(Duration duration) {
    if (duration.inDays >= 1) return '${duration.inDays} 天';
    if (duration.inHours >= 1) return '${duration.inHours} 小时';
    return '${duration.inMinutes} 分钟';
  }
}
