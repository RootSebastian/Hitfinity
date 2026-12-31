import 'package:flutter/material.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../widgets/hit_widgets.dart';
import 'arena_screen.dart';
import 'body_weight_screen.dart';
import 'home_screen.dart';
import 'steps_screen.dart';
import 'summary_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _selectedIndex = 2;

  static const _items = [
    (
      Icons.fitness_center_outlined,
      Icons.fitness_center_rounded,
      'Train',
    ),
    (
      Icons.restaurant_outlined,
      Icons.restaurant_rounded,
      'Diet',
    ),
    (
      Icons.grid_view_outlined,
      Icons.grid_view_rounded,
      'Summary',
    ),
    (
      Icons.directions_walk_outlined,
      Icons.directions_walk_rounded,
      'Steps',
    ),
    (
      Icons.emoji_events_outlined,
      Icons.emoji_events_rounded,
      'Arena',
    ),
  ];

  Widget _screen() => switch (_selectedIndex) {
        0 => HomeScreen(onOpenTab: _openTab),
        1 => const BodyWeightScreen(),
        2 => SummaryScreen(onOpenTab: _openTab),
        3 => const StepsScreen(),
        _ => const ArenaScreen(),
      };

  void _openTab(int i) => _select(i);

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 700;

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            _rail(context),
            VerticalDivider(
              thickness: 1,
              width: 1,
              color: AppTheme.hairlineOf(context),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 840),
                  child: _screen(),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      body: _screen(),
      bottomNavigationBar: _bottomNav(),
    );
  }

  Widget _rail(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return NavigationRail(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (i) {
        HitHaptics.selectionClick();
        _select(i);
      },
      labelType: NavigationRailLabelType.all,
      backgroundColor: pal.surface,
      indicatorColor: pal.accent.withValues(alpha: isDark ? 0.16 : 0.24),
      selectedIconTheme: IconThemeData(color: pal.accentText),
      unselectedIconTheme: IconThemeData(color: pal.textMuted),
      selectedLabelTextStyle: TextStyle(
        color: pal.text,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: pal.textMuted,
        fontWeight: FontWeight.w500,
        fontSize: 12,
      ),
      destinations: [
        for (final item in _items)
          NavigationRailDestination(
            icon: Icon(item.$1),
            selectedIcon: Icon(item.$2),
            label: Text(item.$3),
          ),
      ],
    );
  }

  Widget _bottomNav() {
    return HitBottomNav(
      items: [
        for (final item in _items)
          HitNavItem(item.$1, item.$3, activeIcon: item.$2),
      ],
      selectedIndex: _selectedIndex,
      centerIndex: 2,
      onChanged: _select,
    );
  }

  void _select(int i) {
    if (i == _selectedIndex) return;
    setState(() => _selectedIndex = i);
  }
}
