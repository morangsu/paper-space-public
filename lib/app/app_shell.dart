import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/frame_trace.dart';
import '../core/providers.dart';
import '../core/strings.dart';
import '../core/theme/tokens.dart';
import '../features/settings/reminder_bootstrap.dart';
import '../features/ai/embedding_bootstrap.dart';
import '../features/sync/sync_bootstrap.dart';
import '../features/practice/practice_sync_bootstrap.dart';
import '../features/settings/settings_repository.dart';

typedef NavDest = ({String id, String label, IconData icon, IconData active});

/// 手机底栏本身的高度（不含系统安全区）。
///
/// 64 是 NavigationBar 的标准高度 + 上下各 10 的浮起边距的一半，
/// 与 [AppNavChrome] 里给底栏留的间距配套。
const double kMobileNavBarHeight = 64 + 10;

/// 手势条区域的最小安全高度（dp）。
///
/// Android 的手势条视觉高度约 24dp，用来接收上滑手势的区域更大一些。
/// 部分 ROM（实测 vivo Android 13）不把这块报进 viewPadding，
/// 这时按 30dp 兜底。
const double kGestureBarMinInset = 30;

/// 底部滚动内容要留多少空白，才不会被悬浮底栏和手势条盖住。
///
/// 为什么要这个函数：底栏是 `extendBody: true` 浮在内容之上的（玻璃质感），
/// Scaffold 不会替 body 让位，所以每个页面只能自己加底部 padding。
/// 之前各页各写各的（150 / 96 / 84），而且**都没算系统手势条**——
/// 手势导航下那 24dp 会被底栏压住，最后一行内容摸不到也看不见。
///
/// 现在统一取：安全区底部（三键 48 / 手势 24，全屏时 0）+ 底栏高度。
double navContentBottomInset(BuildContext context) {
  // 实测踩到的坑：这台 vivo（Android 13 + 手势导航）上
  // MediaQuery.viewPadding.bottom 报的是 **0**，虽然底栏下方确实还有
  // 约 30dp 的手势条区域（屏幕 2400px，应用可用 2309px，底栏止于 2309）。
  // 只信 viewPadding 就会算出比原来还小的留白，内容反而被压得更狠。
  //
  // 所以取「系统报的值」与「手势条最小安全高度」的较大者：
  // 系统报了就用系统的（三键 48dp 那种会把值报出来），
  // 没报就按手势条的标准高度兜底，宁可多留一点也不能让内容被遮。
  final reported = MediaQuery.viewPaddingOf(context).bottom;
  final safe = reported > 0 ? reported : kGestureBarMinInset;
  // 宽屏（≥640）根本没有悬浮底栏——导航挪到了左边的 rail / 侧栏，
  // 这一层 Scaffold 也不再有 bottomNavigationBar。此时只该让系统安全区，
  // 再把 kMobileNavBarHeight 算进来就是凭空多留 74dp 空白。
  //
  // 实测（平板 1024×640）：复习卡片下沿止于 552，视口 640，
  // 底下白空 88dp。修掉后卡片能一直长到安全区。
  final width = MediaQuery.sizeOf(context).width;
  if (width >= kNavRailBreakpoint) {
    return safe;
  }
  return safe + kMobileNavBarHeight;
}

/// 五个一级入口（v2：总览 / 复习 / 卡库 / AI / 设置）。
///
/// 主壳、壳外页面、以及「外观页可调顺序」共用这一份；顺序调整只影响 <640 的底部导航。
const List<NavDest> kNavDestinations = [
  (
    id: 'overview',
    label: AppStrings.navOverview,
    icon: Icons.dashboard_outlined,
    active: Icons.dashboard,
  ),
  (
    id: 'review',
    label: AppStrings.navReview,
    // v3.8（用户口径）：复习是「读书」，图标换成一本翻开的书。
    // 卡库已占用 library_books（一摞书），auto_stories（摊开的书页）
    // 与它在 24dp 下区分度足够，且和侧栏 logo 同源。
    icon: Icons.auto_stories_outlined,
    active: Icons.auto_stories,
  ),
  (
    id: 'library',
    label: AppStrings.navLibrary,
    icon: Icons.library_books_outlined,
    active: Icons.library_books,
  ),
  (
    id: 'ai',
    label: AppStrings.navAi,
    icon: Icons.auto_awesome_outlined,
    active: Icons.auto_awesome,
  ),
  (
    id: 'settings',
    label: AppStrings.navSettings,
    icon: Icons.settings_outlined,
    active: Icons.settings,
  ),
];

/// 宽屏左侧导航的独立「刷题」入口。
///
/// 刷题不占底部导航（手机仍保持 5 个一级入口），只在 rail / 侧栏出现。
const NavDest kPracticeNavDestination = (
  id: 'practice',
  label: '刷题',
  icon: Icons.quiz_outlined,
  active: Icons.quiz,
);

/// 与 [kNavDestinations] 一一对应的一级路由。
const List<String> kNavBranchPaths = [
  '/overview',
  '/review',
  '/library',
  '/ai',
  '/settings',
];

/// 手机端默认底部导航顺序（v2 契约 §7.3）：设置 · AI · 总览 · 复习 · 卡库。
const List<String> kDefaultMobileNavOrder = [
  'settings',
  'ai',
  'overview',
  'review',
  'library',
];

/// 断点（v2 契约 §1 / §7.21）：640 以下底部导航、641–1023 图标轨、≥1024 侧栏。
const double kNavRailBreakpoint = 640;
const double kNavSideBarBreakpoint = 1024;
const double kNavRailWidth = 88;
const double kNavSideBarWidth = 220;

/// 按 [order] 排序后的导航项；[order] 缺项时按默认顺序补齐。
List<NavDest> orderedNavDestinations(List<String> order) {
  if (order.isEmpty) {
    return [for (final id in kDefaultMobileNavOrder) _byId(id)!];
  }
  final result = <NavDest>[];
  for (final id in order) {
    final dest = _byId(id);
    if (dest != null && !result.contains(dest)) result.add(dest);
  }
  for (final dest in kNavDestinations) {
    if (!result.contains(dest)) result.add(dest);
  }
  return result;
}

NavDest? _byId(String id) {
  for (final dest in kNavDestinations) {
    if (dest.id == id) return dest;
  }
  return null;
}

int navIndexById(String id) => kNavDestinations.indexWhere((d) => d.id == id);

/// 宽屏导航壳：≥1024 侧栏、≥640 图标轨；更窄时由调用方决定要不要底部导航。
///
/// [currentIndex] 为 null 表示当前页不属于一级入口（壳外页面），
/// 此时 rail/侧栏照常展示、只是没有选中项。
class AppNavChrome extends StatefulWidget {
  const AppNavChrome({
    super.key,
    required this.child,
    required this.currentIndex,
    required this.onSelect,
    this.onPractice,
    this.practiceSelected = false,
    this.showBottomBar = true,
    this.mobileOrder = kDefaultMobileNavOrder,
    this.extendBodyBehindNav = true,
  });

  final Widget child;
  final int? currentIndex;
  final ValueChanged<int> onSelect;

  /// 宽屏 rail / 侧栏的「刷题」入口；null 时不显示（例如手机底栏）。
  final VoidCallback? onPractice;
  final bool practiceSelected;
  final bool showBottomBar;

  /// 手机底栏是否让内容延伸到它后面（玻璃底栏的浮起感）。
  ///
  /// 为 false 时内容止步于底栏上沿——AI 会话页要的就是这个：
  /// 输入框下方留一条干净的 10px 间距，而不是压在底栏上。
  final bool extendBodyBehindNav;

  /// 底部导航顺序（只影响 <640）。
  final List<String> mobileOrder;

  @override
  State<AppNavChrome> createState() => _AppNavChromeState();
}

class _AppNavChromeState extends State<AppNavChrome> {
  /// 跨断点保留页面 State：手机 ↔ 图标轨 ↔ 侧栏切换时，
  /// 内容子树会被搬到不同的父节点下；没有这个 key，Flutter 会重建
  /// 整棵内容子树，刷题进度、滚动位置等都会丢。
  final GlobalKey _childKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final content = KeyedSubtree(
      key: _childKey,
      child: widget.child,
    );

    if (width >= kNavSideBarBreakpoint) {
      return _SideBarLayout(
        currentIndex: widget.currentIndex,
        onSelect: widget.onSelect,
        onPractice: widget.onPractice,
        practiceSelected: widget.practiceSelected,
        child: content,
      );
    }
    if (width >= kNavRailBreakpoint) {
      return _RailLayout(
        currentIndex: widget.currentIndex,
        onSelect: widget.onSelect,
        onPractice: widget.onPractice,
        practiceSelected: widget.practiceSelected,
        child: content,
      );
    }
    if (!widget.showBottomBar) {
      return content;
    }

    final destinations = orderedNavDestinations(widget.mobileOrder);
    final selectedId = widget.currentIndex == null
        ? null
        : kNavDestinations[widget.currentIndex!].id;
    final mobileIndex = selectedId == null
        ? null
        : destinations.indexWhere((d) => d.id == selectedId);

    return Scaffold(
      extendBody: widget.extendBodyBehindNav,
      // 性能测量：把手势滚动活动打点进帧流（只在 frame_trace 构建里生效）。
      // 打点必须包在**真正承载滚动的那一层**——放在 ShelledPage 上收不到主壳
      // 里的滚动通知（第一轮就是这么漏的，marks=0）。这里包 Scaffold 的 body，
      // 主壳五页全都经过它。
      body: ScrollActivityProbe(child: content),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: NavigationBar(
              selectedIndex: mobileIndex == null || mobileIndex < 0
                  ? 0
                  : mobileIndex,
              onDestinationSelected: (index) {
                final dest = destinations[index];
                final target = navIndexById(dest.id);
                if (target >= 0) widget.onSelect(target);
              },
              destinations: [
                for (final d in destinations)
                  NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.active),
                    label: d.label,
                  ),
              ],
            ),
          ),
        ),
      ),
      backgroundColor: t.colors.bg,
    );
  }
}

/// 壳外页面（/stats、/sync、/card/:id 等）的宽屏包装。
///
/// ≥640 时补上与主壳同款的 rail/侧栏，内容仍由各页面自己的 Scaffold 负责；
/// 窄屏原样返回——手机上继续是「整屏推入 + 系统返回」。
class ShelledPage extends StatefulWidget {
  const ShelledPage({
    super.key,
    required this.child,
    this.mobileOrder = kDefaultMobileNavOrder,
    this.mobileBottomNav = false,
    this.mobileBottomNavIndex,
    this.extendBodyBehindNav = true,
  });

  final Widget child;
  final List<String> mobileOrder;

  /// 手机上是否也显示底部导航（默认否：壳外页面走「整屏推入 + 系统返回」）。
  ///
  /// AI 会话页要保留导航栏，所以显式打开。
  final bool mobileBottomNav;

  /// 手机底栏要高亮哪一项；null 表示不高亮（壳外页面）。
  final int? mobileBottomNavIndex;

  /// 内容是否延伸到手机底栏后面（见 [AppNavChrome.extendBodyBehindNav]）。
  final bool extendBodyBehindNav;

  @override
  State<ShelledPage> createState() => _ShelledPageState();
}

class _ShelledPageState extends State<ShelledPage> {
  /// 手机竖屏 ↔ 横屏 / 平板断点切换时，ShelledPage 的布局会从
  /// 「直接返回 child」变成「套上导航壳」。用一个稳定的 GlobalKey 包住
  /// child，让 Flutter 把内容子树搬过去而不是销毁重建，避免刷题等页面
  /// 在旋转屏幕后丢失进度。
  final GlobalKey _childKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < kNavRailBreakpoint;
    final content = KeyedSubtree(key: _childKey, child: widget.child);
    if (narrow && !widget.mobileBottomNav) return content;
    final path = _currentPath(context);
    final inPractice =
        path == '/practice' || (path != null && path.startsWith('/practice/'));
    void openPractice() {
      if (path == '/practice') return;
      if (inPractice) {
        context.go('/practice');
      } else {
        context.push('/practice');
      }
    }

    if (narrow) {
      return AppNavChrome(
        currentIndex: widget.mobileBottomNavIndex,
        onSelect: (index) => context.go(kNavBranchPaths[index]),
        onPractice: openPractice,
        practiceSelected: inPractice,
        showBottomBar: true,
        mobileOrder: widget.mobileOrder,
        extendBodyBehindNav: widget.extendBodyBehindNav,
        child: content,
      );
    }
    return AppNavChrome(
      currentIndex: widget.mobileBottomNavIndex,
      onSelect: (index) => context.go(kNavBranchPaths[index]),
      onPractice: openPractice,
      practiceSelected: inPractice,
      showBottomBar: false,
      mobileOrder: widget.mobileOrder,
      child: content,
    );
  }
}

String? _currentPath(BuildContext context) {
  try {
    return GoRouterState.of(context).uri.path;
  } catch (_) {
    // 单元测试有时在无 GoRouter 的 MaterialApp 里直接 pump ShelledPage。
    return null;
  }
}

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // v2 契约 §7.3：底部导航顺序可在「外观」里调，只影响 <640。
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    // v3.12：每次进主壳都按当前设置校准一次提醒（没卡就取消、有卡就排上）。
    return PracticeSyncBootstrap(
      child: SyncBootstrap(
        child: EmbeddingBootstrap(
          child: ReminderBootstrap(
            child: AppNavChrome(
              currentIndex: navigationShell.currentIndex,
              onSelect: (index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
              onPractice: () => context.push('/practice'),
              mobileOrder: settings.navOrder,
              child: navigationShell,
            ),
          ),
        ),
      ),
    );
  }
}

class _RailLayout extends StatelessWidget {
  const _RailLayout({
    required this.child,
    required this.currentIndex,
    required this.onSelect,
    this.onPractice,
    this.practiceSelected = false,
  });

  final Widget child;
  final int? currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback? onPractice;
  final bool practiceSelected;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(
              width: kNavRailWidth,
              child: NavigationRail(
                minWidth: kNavRailWidth,
                selectedIndex: currentIndex,
                onDestinationSelected: onSelect,
                labelType: NavigationRailLabelType.all,
                // 横屏手机/矮窗口（如 800×400）下 5 个一级入口 + 刷题入口会超过屏高；
                // NavigationRail 自带滚动，避免溢出。
                scrollable: true,
                destinations: [
                  for (final d in kNavDestinations)
                    NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.active),
                      label: Text(
                        d.label,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
                trailing: onPractice == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Tooltip(
                          message: kPracticeNavDestination.label,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: onPractice,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    practiceSelected
                                        ? kPracticeNavDestination.active
                                        : kPracticeNavDestination.icon,
                                    size: 22,
                                    color: practiceSelected
                                        ? t.colors.accentStrong
                                        : t.colors.text3,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    kPracticeNavDestination.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: practiceSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: practiceSelected
                                          ? t.colors.accentStrong
                                          : t.colors.text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            VerticalDivider(width: 1, color: t.colors.border),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _SideBarLayout extends StatelessWidget {
  const _SideBarLayout({
    required this.child,
    required this.currentIndex,
    required this.onSelect,
    this.onPractice,
    this.practiceSelected = false,
  });

  final Widget child;
  final int? currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback? onPractice;
  final bool practiceSelected;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: kNavSideBarWidth,
              color: t.colors.rail,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: t.colors.accent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.auto_stories,
                            size: 18,
                            color: t.colors.onAccent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          AppStrings.appName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < kNavDestinations.length; i++)
                    _SideBarItem(
                      dest: kNavDestinations[i],
                      selected: currentIndex == i,
                      onTap: () => onSelect(i),
                    ),
                  if (onPractice != null) ...[
                    const SizedBox(height: 4),
                    _SideBarItem(
                      dest: kPracticeNavDestination,
                      selected: practiceSelected,
                      onTap: onPractice!,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _SideBarItem extends StatelessWidget {
  const _SideBarItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });

  final NavDest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    // v2 契约 §7.24：深色/浅色统一「圆点 + 橙字加粗」，不用整块底色。
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                child: Icon(
                  selected ? dest.active : dest.icon,
                  size: 20,
                  color: selected ? t.colors.accentStrong : t.colors.text3,
                ),
              ),
              const SizedBox(width: 12),
              if (selected) ...[
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: t.colors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                dest.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? t.colors.accentStrong : t.colors.text2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
