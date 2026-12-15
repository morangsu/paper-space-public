import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../ui_flags.dart';
import 'tokens.dart';

/// 纸张噪点：纸张纹理，跟随主题切换明暗。
///
/// **v3.7：整屏预渲染一次，之后只是贴一张图。**
///
/// 原来一次 paint 里要画 200–2600 个小矩形（按面积算，1080×2400 是 2600 个）。
/// 外面虽然包了 RepaintBoundary，但那层是**整屏**大小，滚动时仍要参与合成；
/// 真机实测把它整个关掉 raster p50 还能降约 1.1ms（4085 vs 5168µs）。
///
/// 所以改成：第一次拿到尺寸时离屏画一遍（同一颗种子，点位与旧实现一致），
/// 之后每帧只 drawImage 一次。**像素与旧实现相同**——
/// 比平铺方案好：平铺会在 96px 网格上出现可辨认的重复花纹（试过，看得出来）。
class PaperNoise extends StatefulWidget {
  const PaperNoise({super.key, this.opacity = 0.035});

  final double opacity;

  @override
  State<PaperNoise> createState() => _PaperNoiseState();
}

class _PaperNoiseState extends State<PaperNoise> {
  ui.Image? _image;
  Size? _size;
  Color? _color;
  double? _opacity;
  bool _building = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    _color = dark ? Colors.white : const Color(0xFF6B4A2A);
    _opacity = dark ? widget.opacity * 1.6 : widget.opacity;
  }

  Future<void> _ensureImage(Size size) async {
    if (_building) return;
    if (_image != null && _size == size) return;
    _building = true;
    // 旧实现的两个参数，原样搬过来，保证纹理密度与随机序列一模一样。
    final random = math.Random(20261211);
    final paint = Paint()..isAntiAlias = false;
    final count = (size.width * size.height / 2600).clamp(200, 2600).toInt();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (var i = 0; i < count; i++) {
      final alpha = (random.nextDouble() * 0.9 + 0.1) * (_opacity ?? 0.035);
      paint.color = (_color ?? const Color(0xFF6B4A2A)).withValues(alpha: alpha);
      canvas.drawRect(
        Rect.fromLTWH(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
          1.2,
          1.2,
        ),
        paint,
      );
    }
    try {
      final image = await recorder.endRecording().toImage(
        size.width.ceil(),
        size.height.ceil(),
      );
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
        _size = size;
      });
    } finally {
      _building = false;
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          if (size.isEmpty) return const SizedBox.shrink();
          if (_image == null || _size != size) {
            // 不在 build 里直接算：首帧后补，晚一帧出现肉眼看不出来。
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _ensureImage(size),
            );
          }
          final image = _image;
          return RepaintBoundary(
            child: image == null
                ? const SizedBox.shrink()
                : RawImage(
                    image: image,
                    width: size.width,
                    height: size.height,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.none,
                  ),
          );
        },
      ),
    );
  }
}

/// 通用卡片：surface 底 + 1px cardLine 描边 + 低对比阴影（与原型 .card 对齐）。
class PaperCard extends StatelessWidget {
  const PaperCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius,
    this.elevated = false,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? radius;
  final bool elevated;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final r = radius ?? t.radii.lg;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? t.colors.surface,
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: t.colors.cardLine),
        boxShadow: elevated ? t.shadow2 : t.shadow1,
      ),
      // 卡片内常有 ListTile/InkWell：Container 的底色会挡住 Material 祖先的 ink，
      // Flutter 会报「ListTile background color or ink splashes may be invisible」。
      // 在装饰与内容之间加一层透明 Material，ink 就画在卡片底色之上。
      child: Material(type: MaterialType.transparency, child: child),
    );
    // 阴影不便宜，但卡片内容在滚动时只是平移、并不重画。
    // 包一层 RepaintBoundary 让框架复用上一层光栅结果——**视觉完全不变**，
    // 只是不再每帧重跑一遍高斯模糊（v3.7 实测见 docs/V3.7-掉帧优化.md）。
    final Widget card = RepaintBoundary(child: box);
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(r),
        onTap: onTap,
        child: card,
      ),
    );
  }
}

/// 顶部标题区：可选左侧返回、标题、右侧动作。
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.showBack = false,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 12),
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool showBack;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: [
          // v2 契约 §7.11：返回按钮默认隐藏（手机/平板走系统返回），
          // 只有调试开关打开时才渲染。showBack 保留为「这一页允许有返回」的语义。
          if (showBack && showPageBackButtons)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                color: t.colors.text2,
                tooltip: '返回',
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 窄屏 + 多个操作图标时标题别再折成两行；放不下就省略。
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      subtitle!,
                      style: TextStyle(fontSize: 13, color: t.colors.hint),
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// 胶囊按钮（科目切换 / 过滤条件）。
class PaperPill extends StatelessWidget {
  const PaperPill({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.selected = false,
    this.trailingArrow = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool selected;
  final bool trailingArrow;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? t.colors.accentSoft : t.colors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? t.colors.accent.withValues(alpha: 0.45)
                  : t.colors.border,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? t.colors.accentStrong : t.colors.text3,
                ),
                const SizedBox(width: 6),
              ],
              // 大字号 / 窄容器（如复习页顶栏的科目胶囊）下标签不能撑破一行：
              // 用 Flexible 让它在有界宽度里收窄并省略。
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? t.colors.accentStrong : t.colors.text2,
                  ),
                ),
              ),
              if (trailingArrow) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: 16,
                  color: t.colors.text3,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 空状态：图标 + 标题 + 说明 + 可选操作。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.hint,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String title;
  final String? hint;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: t.colors.accentSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, color: t.colors.accentStrong, size: 28),
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  hint!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.7,
                    color: t.colors.hint,
                  ),
                ),
              ),
            if (action != null)
              Padding(padding: const EdgeInsets.only(top: 20), child: action),
          ],
        ),
      ),
    );
  }
}

/// 顶部细进度条：左侧轨道 + 右侧「已评/总数」文字。
class SessionProgress extends StatelessWidget {
  const SessionProgress({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final value = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 8,
              backgroundColor: t.colors.progress,
              valueColor: AlwaysStoppedAnimation(t.colors.accent),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$done / $total',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.colors.text3,
          ),
        ),
      ],
    );
  }
}

/// 四档评分按钮：只显示档位词，**不再带预计间隔**（v2 契约 §7.9：减少干扰）。
///
/// 配色统一「浅底 + 同色系深字」；「良好」用热力 1 档浅桃底 + accentStrong 深字，
/// 需要时用 [background] 单独指定底色。
class GradeButton extends StatelessWidget {
  const GradeButton({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.background,
    this.enabled = true,
    this.highlighted = false,
  });

  final String label;

  /// 文字与描边颜色。
  final Color color;

  /// 底色；为空时用 [color] 的 10% 透明度。
  final Color? background;
  final VoidCallback onPressed;
  final bool enabled;

  /// 选择题答完后给「建议评分」加粗描边（仍可点其它档）。
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(t.radii.md),
            onTap: enabled ? onPressed : null,
            child: Ink(
              // 固定 56 高在系统字号 1.3 倍时会溢出 1px（真机巡检抓到的）。
              // 改成最小高度 + 内边距，让文字放大时按钮跟着长。
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: background ?? color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(t.radii.md),
                border: Border.all(
                  color: color.withValues(alpha: highlighted ? 0.95 : 0.42),
                  width: highlighted ? 2 : 1,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 统计数字块（卡库/科目详情页顶部）。
class StatBlock extends StatelessWidget {
  const StatBlock({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: color ?? t.colors.text,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12, color: t.colors.hint)),
      ],
    );
  }
}

/// 宽屏下的正文宽度上限：可用宽度超过 [maxWidth] 时把左右留白加宽，让正文/表单居中。
///
/// 用 [Padding] 收窄而不是 Center + ConstrainedBox：滚动视图要保持有界的高度约束，
/// Center 会把高度也变成 loose，ListView 视口尺寸就不可控了。手机竖屏完全不受影响。
const double kContentMaxWidth = 840;

class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = kContentMaxWidth,
  }) : assert(maxWidth > 0, 'maxWidth 必须为正数');

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        if (!available.isFinite || available <= maxWidth) {
          return child;
        }
        final side = (available - maxWidth) / 2;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: child,
        );
      },
    );
  }
}

/// 整屏页面（不经 AppShell）的整页留白：窗口宽过 [kContentMaxWidth] 时两侧对称加宽，
/// 让正文/表单居中；窄屏保持 [horizontal]。
///
/// 嵌在 AppShell 里的页面（设置、编辑器）不要用这个——那里 MediaQuery 拿到的是窗口宽，
/// 而可用宽度已经扣掉了 rail/侧栏，会算出过窄的正文；那种页面用 [ContentWidth]。
EdgeInsets contentPadding(
  BuildContext context, {
  double horizontal = 20,
  double top = 0,
  double bottom = 32,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final side = width > kContentMaxWidth
      ? (width - kContentMaxWidth) / 2
      : horizontal;
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}

/// 卡片右上角的收藏飘带（v3.8 契约 §2.16）。
///
/// 之前它只是个 [ClipPath] 装饰。现在它是**按钮**：点一下收藏，再点取消。
/// 未收藏 = 浅填充 + 描边（保持原视觉），已收藏 = 实心。
/// 绘制仍是 22×44，点击区补到 48 宽，不挡正文。
class BookmarkRibbon extends StatelessWidget {
  const BookmarkRibbon({
    super.key,
    required this.starred,
    required this.color,
    this.onTap,
  });

  /// 已收藏？决定空心还是实心。
  final bool starred;

  /// 主色（取主题 accent）。
  final Color color;

  /// 为 null 时是不可点的纯装饰（混合复习页等只需展示的地方）。
  final VoidCallback? onTap;

  static const double _w = 22;
  static const double _h = 44;

  @override
  Widget build(BuildContext context) {
    final fill = starred ? color : color.withValues(alpha: 0.22);
    final painter = CustomPaint(
      size: const Size(_w, _h),
      painter: _RibbonPainter(fill: fill, stroke: color, starred: starred),
    );
    if (onTap == null) {
      return SizedBox(width: _w, height: _h, child: painter);
    }
    return Semantics(
      button: true,
      label: starred ? '取消收藏' : '收藏这张卡',
      child: Tooltip(
        message: starred ? '取消收藏' : '收藏',
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          containedInkWell: false,
          child: SizedBox(
            width: 48,
            height: _h,
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 26),
                child: painter,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter({
    required this.fill,
    required this.stroke,
    required this.starred,
  });

  final Color fill;
  final Color stroke;
  final bool starred;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 8)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    if (!starred) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = stroke.withValues(alpha: 0.55),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RibbonPainter old) =>
      old.fill != fill || old.starred != starred;
}
