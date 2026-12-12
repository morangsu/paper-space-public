import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/strings.dart';
import '../core/theme/tokens.dart';

typedef NavDest = ({String label, IconData icon, IconData active});

/// 四个一级入口：主壳（StatefulShellRoute）与「壳外页面」共用这一份。
const List<NavDest> kNavDestinations = [
  (
    label: AppStrings.navReview,
    icon: Icons.style_outlined,
    active: Icons.style,
  ),
  (
    label: AppStrings.navLibrary,
    icon: Icons.library_books_outlined,
    active: Icons.library_books,
  ),
  (
    label: AppStrings.navEditor,
    icon: Icons.add_circle_outline,
    active: Icons.add_circle,
  ),
  (
    label: AppStrings.navSettings,
    icon: Icons.settings_outlined,
    active: Icons.settings,
  ),
];

/// 与 [kNavDestinations] 一一对应的一级路由，供壳外页面的导航跳转使用。
const List<String> kNavBranchPaths = [
  '/review',
  '/library',
  '/editor',
  '/settings',
];

/// 宽屏导航壳：≥1024 侧栏、≥600 rail；更窄时由调用方决定要不要底部导航。
///
/// [currentIndex] 为 null 表示当前页不属于四个一级入口（壳外页面），
/// 此时 rail/侧栏照常展示、只是没有选中项——比直接抹掉导航更符合宽屏预期。
class AppNavChrome extends StatelessWidget {
  const AppNavChrome({
    super.key,
    required this.child,
    required this.currentIndex,
    required this.onSelect,
    this.showBottomBar = true,
  });

  final Widget child;
  final int? currentIndex;
  final ValueChanged<int> onSelect;
  final bool showBottomBar;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final width = MediaQuery.sizeOf(context).width;

    if (width >= 1024) {
      return _SideBarLayout(
        currentIndex: currentIndex,
        onSelect: onSelect,
        child: child,
      );
    }
    if (width >= 600) {
      return _RailLayout(
        currentIndex: currentIndex,
        onSelect: onSelect,
        child: child,
      );
    }
    if (!showBottomBar) {
      return child;
    }
    return Scaffold(
      extendBody: true,
      body: child,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: NavigationBar(
              selectedIndex: currentIndex ?? 0,
              onDestinationSelected: onSelect,
              destinations: [
                for (final d in kNavDestinations)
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
/// ≥600dp 时补上与主壳同款的 rail/侧栏，内容仍由各页面自己的 Scaffold 负责；
/// 窄屏原样返回——手机上继续是「整屏推入 + 返回箭头」，行为不变。
class ShelledPage extends StatelessWidget {
  const ShelledPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return child;
    }
    return AppNavChrome(
      currentIndex: null,
      onSelect: (index) => context.go(kNavBranchPaths[index]),
      showBottomBar: false,
      child: child,
    );
  }
}

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return AppNavChrome(
      currentIndex: navigationShell.currentIndex,
      onSelect: (index) => navigationShell.goBranch(
        index,
        initialLocation: index == navigationShell.currentIndex,
      ),
      child: navigationShell,
    );
  }
}

class _RailLayout extends StatelessWidget {
  const _RailLayout({
    required this.child,
    required this.currentIndex,
    required this.onSelect,
  });

  final Widget child;
  final int? currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              minWidth: 72,
              selectedIndex: currentIndex,
              onDestinationSelected: onSelect,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in kNavDestinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.active),
                    label: Text(d.label),
                  ),
              ],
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
  });

  final Widget child;
  final int? currentIndex;
  final ValueChanged<int> onSelect;

  static const double _width = 220;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: _width,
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? t.colors.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  selected ? dest.active : dest.icon,
                  size: 20,
                  color: selected ? t.colors.accentStrong : t.colors.text3,
                ),
                const SizedBox(width: 12),
                Text(
                  dest.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? t.colors.accentStrong : t.colors.text2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
