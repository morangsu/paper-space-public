import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// 数据变化后的向量补齐与 ANN 预建。
///
/// 为什么需要：改卡/导入/同步/恢复只把 embedding 标脏或写入新卡，
/// 补齐原来只在启动时跑一次——新卡、改过的卡要等下次冷启动才拿到向量，
/// 5000 卡科目首次到阈值也要等用户第一次提问才花几十秒建 IVF。
/// 这里监听 dataRevision：有变化就后台补齐，补齐完把到阈值的科目预建索引。
///
/// 失败只记诊断、不弹窗、不挡任何页面（向量是锦上添花）。
class EmbeddingBootstrap extends ConsumerStatefulWidget {
  const EmbeddingBootstrap({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<EmbeddingBootstrap> createState() => _EmbeddingBootstrapState();
}

class _EmbeddingBootstrapState extends ConsumerState<EmbeddingBootstrap> {
  bool _running = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    // 首帧后补一次：启动时若刚新导入/改过卡，不用等用户去别处触发。
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _run(forcePrewarm: true),
    );
  }

  Future<void> _run({bool forcePrewarm = false}) async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        final indexer = ref.read(embeddingIndexerProvider);
        final pending = await indexer.pendingCount();
        if (pending > 0) {
          await indexer.requestBackfill();
          // 补齐完成后，已到 5000 张阈值的科目在后台预建 IVF：
          // 用户第一次提问时直接用现成索引，不会无声卡几十秒。
          await ref.read(vectorRecallProvider).prewarmEligible();
        } else if (forcePrewarm) {
          // 启动时本来就没有待补齐的：也可能已有 5000 张卡但索引没建（上次没建完）。
          await ref.read(vectorRecallProvider).prewarmEligible();
          forcePrewarm = false;
        }
      } while (_again);
    } on Object {
      // 有意降级：向量补齐/预建失败不弹错，下次数据变化或启动会再试。
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(dataRevisionProvider, (_, _) {
      // 一次保存/导入会连着 bump 几次，_running 合并成一轮；
      // 复习评分也会触发 bump，但 pendingCount() 是单条 COUNT，很便宜。
      unawaited(_run());
    });
    return widget.child;
  }
}
