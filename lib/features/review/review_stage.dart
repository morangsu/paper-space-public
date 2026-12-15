import 'package:material_ui/material_ui.dart';

import '../../core/theme/paper_widgets.dart';
import '../../core/theme/tokens.dart';

/// 复习卡片阶段（v3.8）。
///
/// 为什么要有这一层：v3.7 及以前的复习页，卡片高度**随文字长短变**，
/// 「显示答案 / 四档评分」贴在卡片下面，于是每翻一张卡，按钮就跟着上下跳。
/// 手指记不住位置，连点两下就会点到不同的档位。
///
/// 现在把三样东西钉死：
///   1. 答题区（整个卡片）高度固定 = 可用高度，**内容超了在卡片内滚动**
///   2. 「显示答案 / 四档评分」共用卡片底部同一块位置（互相替换，位置不变）
///   3. 「第 N / M 张」移出卡片，钉在卡片下方右侧
///
/// 卡片后面再垫两张「后卡」，下沿各露 8dp，表示「后面还有卡」。
/// 纯装饰，不吃高度、不接手势。
class ReviewStage extends StatelessWidget {
  const ReviewStage({
    super.key,
    required this.header,
    required this.content,
    required this.controls,
    this.ribbon,
    this.footerHint,
    this.trailingBadge,
    this.peekCount = 2,
  });

  /// 卡片顶栏（卡型 / 状态徽标 + 卡型筛选条）。
  final Widget header;

  /// 卡片正文（逐块给出，由本组件负责在卡片内滚动）。
  final List<Widget> content;

  /// 底部操作区：「显示答案」或四档评分，二者占同一块位置。
  final Widget controls;

  /// 右上角飘带（收藏）。为空则不画。
  final Widget? ribbon;

  /// 操作区下方的提示语（如「这次想起来有多费劲？」）。为空则不占位。
  final String? footerHint;

  /// 飘带左侧的小徽标（混合复习的科目胶囊）。为空则不画。
  final Widget? trailingBadge;

  /// 后卡露出的张数。
  final int peekCount;

  /// 每张后卡的下沿露出高度。
  static const double peekStep = 8;

  /// 后卡左右各内收多少（越靠后越窄，形成层次）。
  static const double peekInset = 15;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // 后卡总共要从答题区底部让出的高度。
    final stackDepth = peekStep * peekCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 后卡：从最远那张画起，越远越窄、越往下。
              for (var i = peekCount; i >= 1; i--)
                Positioned(
                  left: peekInset * i,
                  right: peekInset * i,
                  top: peekStep * i,
                  bottom: 0,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        // 越靠后越淡，读起来是「一摞纸」而不是「一个描边框」。
                        color: Color.lerp(
                          t.colors.surface,
                          t.colors.bg,
                          0.06 * i,
                        ),
                        borderRadius: BorderRadius.circular(t.radii.xl),
                        border: Border.all(color: t.colors.cardLine),
                      ),
                    ),
                  ),
                ),
              // 最前面那张：真正的内容卡。
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: stackDepth,
                child: PaperCard(
                  padding: EdgeInsets.zero,
                  radius: t.radii.xl,
                  elevated: true,
                  child: Stack(
                    children: [
                      Padding(
                        // 右侧留 56 给飘带；底部留出操作区的内边距。
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 顶栏让位交给 CardStageHeader 自己判：
                            // 一行放得下时它已经扣除飘带宽度，
                            // 折到两行时第二行要用整宽（见那里的注释）。
                            header,
                            const SizedBox(height: 12),
                            // 内容超了在这里滚，**不撑高卡片**——
                            // 卡片一变高，下面按钮就跟着动，这个组件就白做了。
                            Expanded(
                              child: SingleChildScrollView(
                                primary: false,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: content,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            controls,
                            if (footerHint != null) ...[
                              const SizedBox(height: 6),
                              Center(
                                child: Text(
                                  footerHint!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.colors.hint,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (trailingBadge != null)
                        Positioned(
                          top: 14,
                          right: 62,
                          child: trailingBadge!,
                        ),
                      if (ribbon != null)
                        Positioned(top: 0, right: 16, child: ribbon!),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 复习卡片顶栏：左侧卡型/状态徽标，右侧卡型筛选条。
///
/// 排布规则（v3.8）：**优先同一行**；同一行放不下时，筛选条整排落到第二行；
/// 连一整排都放不下时，筛选条才在第二行内部再折。
///
/// 以前是用 `maxWidth < 420` 这个魔法阈值切的：500dp 的卡片明明放得下，
/// 也会被强制换成两行。现在按**实测文字宽度**判定，不再猜。
class CardStageHeader extends StatelessWidget {
  const CardStageHeader({
    super.key,
    required this.badges,
    required this.badgeLabels,
    required this.chipLabels,
    required this.isSelected,
    required this.onChipTap,
    required this.chipBuilder,
    this.rightReserve,
  });

  /// 徽标行（卡型 + 状态），由调用方传入具体 widget。
  final Widget badges;

  /// 徽标上的文字，仅用于量宽（决定要不要换行）。
  final List<String> badgeLabels;

  /// 筛选条的文字（如 全部 / 正反面 / 填空 / 选择 / 自定义）。
  final List<String> chipLabels;

  /// 某个筛选项当前是否选中。
  final bool Function(int index) isSelected;

  /// 点了第几个筛选项。
  final void Function(int index) onChipTap;

  /// 用统一外观构建一个小胶囊。
  final Widget Function(String label, bool selected, VoidCallback onTap)
  chipBuilder;

  /// 一行放得下时右侧要给悬浮徽标（科目胶囊）留的总宽度。
  ///
  /// 默认只给收藏飘带让位（[kRibbonReserve]）；混合复习页右上角还有
  /// 科目胶囊，比飘带更宽，必须把它的实际宽度也算进去，否则宽屏不折行
  /// 时筛选条会被科目胶囊压住（2026-12-15 平板横屏实测）。
  final double? rightReserve;

  /// 胶囊的实测参数，必须与 [_TypeChip] / [_MixTypeChip] 的实际渲染一致，
  /// 否则这里算出来的宽度是假的，换行判断就会错（真机踩到过：算的是 11 号字，
  /// 但实际渲染更宽，结果 5 个胶囊折成三行）。
  static const double _chipFontSize = 10;
  static const double _chipPadH = 7;
  static const double _chipGap = 5;

  /// 右上角飘带要避让的宽度。
  ///
  /// 按飘带**实际占位**算，不是按绘制宽度算：
  /// 飘带 Positioned(right: 16)，可点态的盒子是 48 宽（见 [BookmarkRibbon]），
  /// 所以它从右边沿往里吃掉 16 + 48 = 64。再留 8 的视觉间隙 → 72。
  ///
  /// 为什么必须连整个 48 宽的盒子一起避开：飘带在 Stack 里排在内容之后，
  /// 压在胶囊上面**接走点击**——只躲开 22 宽的图形不够，那 26 宽的
  /// 透明点击区照样会把胶囊的点击抢走。
  ///
  /// 只有「徽标与筛选条同一行」时才需要扣：那时飘带正压在筛选条右端。
  /// 折成两行后，飘带只与第一行的徽标争位置，第二行用整宽。
  static const double kRibbonReserve = 16 + 48 + 8;

  double _textWidth(String text, double fontSize) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  /// 一个胶囊的宽度：文字 + 左右内边距 + 左右描边。
  double _chipWidth(String label) =>
      _textWidth(label, _chipFontSize) + _chipPadH * 2 + 2;

  /// 一个徽标的宽度：图标 12 + 间距 4 + 文字 + 内边距 20 + 描边 2。
  double _badgeWidth(String label) =>
      12 + 4 + _textWidth(label, _chipFontSize) + 20 + 2;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      for (var i = 0; i < chipLabels.length; i++)
        chipBuilder(
          chipLabels[i],
          isSelected(i),
          () => onChipTap(i),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        // 原始可用宽（不含飘带让位）。
        final raw = constraints.maxWidth;
        final chipsOneLine = _rowWidth(
          [for (final l in chipLabels) _chipWidth(l)],
        );
        final badgeWidth = _rowWidth(
          [for (final l in badgeLabels) _badgeWidth(l)],
          gap: 8,
        );

        // 徽标 / 筛选条都要避开右上角飘带与科目胶囊，同一行时可用宽要扣掉它。
        final reserve = rightReserve ?? kRibbonReserve;
        final available = raw - reserve;

        // 1) 同一行：徽标 + 间距 + 筛选条。
        final sameLine = badgeWidth + 10 + chipsOneLine <= available;
        if (sameLine) {
          return Row(
            children: [
              badges,
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: _chipGap,
                    runSpacing: _chipGap,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (var i = 0; i < chips.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            right: i == chips.length - 1 ? 0 : _chipGap,
                          ),
                          child: chips[i],
                        ),
                    ],
                  ),
                ),
              ),
              // 同一行时真的要给飘带让出这段宽度。
              //
              // 之前只把 kRibbonReserve 算进「换不换行」的判断，布局里却没留白：
              // 筛选条靠右对齐，直接压到飘带底下。手机上因为折成了两行才侥幸躲开，
              // 一上宽屏（不折行）就露馅——2026-12-14 真平板实测的 bug。
              SizedBox(width: reserve),
            ],
          );
        }

        // 2) 徽标 + 筛选条放不进一行：徽标独占第一行，筛选条用**整宽**放第二行。
        //
        // 第二行用**完整可用宽**，不再给飘带让位：
        // 真机上（1080px、dp 360）飘带那 48dp 会让 5 个胶囊折成三行，
        // 而用户口径是「优先同一行，放不下才第二行」——最多两行。
        // 飘带只占右侧 22dp 且垂直居中于第一行，不会压到第二行的胶囊。
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: badges),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: _chipGap,
                runSpacing: _chipGap,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                // 两行都放不下（极端窄屏或超大字号）时允许第 3 行，
                // 但不能溢出——Wrap 本身会折，这里只是把可用宽给足。
                children: [
                  for (var i = 0; i < chips.length; i++)
                    Padding(
                      padding: EdgeInsets.only(
                        right: i == chips.length - 1 ? 0 : _chipGap,
                      ),
                      child: chips[i],
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  double _rowWidth(List<double> widths, {double gap = _chipGap}) {
    if (widths.isEmpty) return 0;
    var sum = 0.0;
    for (final w in widths) {
      sum += w;
    }
    return sum + gap * (widths.length - 1);
  }
}
