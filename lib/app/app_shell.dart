import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/strings.dart';
import '../core/theme/tokens.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    (label: AppStrings.navReview, icon: Icons.style_outlined, active: Icons.style),
    (label: AppStrings.navLibrary, icon: Icons.library_books_outlined, active: Icons.library_books),
    (label: AppStrings.navEditor, icon: Icons.add_circle_outline, active: Icons.add_circle),
    (label: AppStrings.navSettings, icon: Icons.settings_outlined, active: Icons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    final width = MediaQuery.sizeOf(context).width;

    if (width >= 1024) {
      return _SideBarLayout(
        navigationShell: navigationShell,
        destinations: _destinations,
        width: 220,
      );
    }
    if (width >= 600) {
      return _RailLayout(navigationShell: navigationShell, destinations: _destinations);
    }
    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: (index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
              destinations: [
                for (final d in _destinations)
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

typedef _Dest = ({String label, IconData icon, IconData active});

class _RailLayout extends StatelessWidget {
  const _RailLayout({required this.navigationShell, required this.destinations});

  final StatefulNavigationShell navigationShell;
  final List<_Dest> destinations;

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
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: (index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.active),
                    label: Text(d.label),
                  ),
              ],
            ),
            VerticalDivider(width: 1, color: t.colors.border),
            Expanded(child: navigationShell),
          ],
        ),
      ),
    );
  }
}

class _SideBarLayout extends StatelessWidget {
  const _SideBarLayout({
    required this.navigationShell,
    required this.destinations,
    required this.width,
  });

  final StatefulNavigationShell navigationShell;
  final List<_Dest> destinations;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = PaperTheme.of(context);
    return Scaffold(
      backgroundColor: t.colors.bg,
      body: SafeArea(
        child: Row(
          children: [
            Container(
              width: width,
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
                          child: Icon(Icons.auto_stories, size: 18, color: t.colors.onAccent),
                        ),
                        const SizedBox(width: 10),
                        Text(AppStrings.appName, style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                  ),
                  for (var i = 0; i < destinations.length; i++)
                    _SideBarItem(
                      dest: destinations[i],
                      selected: navigationShell.currentIndex == i,
                      onTap: () => navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex),
                    ),
                ],
              ),
            ),
            Expanded(child: navigationShell),
          ],
        ),
      ),
    );
  }
}

class _SideBarItem extends StatelessWidget {
  const _SideBarItem({required this.dest, required this.selected, required this.onTap});

  final _Dest dest;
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
