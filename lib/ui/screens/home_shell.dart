import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/apple_components.dart';
import '../widgets/dynamic_island_banner.dart';
import 'analytics_screen.dart';
import 'calendar_hub_screen.dart';
import 'dashboard_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const double _islandBandHeight = 48.0;

  late int _index;
  final List<bool> _visited = [false, false, false, false];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, 3);
    _visited[_index] = true;
  }

  void _selectTab(int idx) {
    if (_index == idx && _visited[idx]) return;
    HapticFeedback.selectionClick();
    setState(() {
      _index = idx;
      _visited[idx] = true;
    });
  }

  Widget _buildTab(int idx) {
    if (!_visited[idx]) {
      return const SizedBox.shrink();
    }
    final content = switch (idx) {
      0 => DashboardScreen(onNavigateTab: _selectTab),
      1 => const CalendarHubScreen(),
      2 => const AnalyticsScreen(),
      _ => const SettingsScreen(),
    };
    final active = _index == idx;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return IgnorePointer(
      ignoring: !active,
      child: AnimatedOpacity(
        opacity: active ? 1.0 : 0.0,
        duration: duration,
        curve: Curves.easeOutCubic,
        child: AnimatedScale(
          scale: active ? 1.0 : 0.985,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: content,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final topPad = mq.padding.top;

    return Scaffold(
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(top: topPad + _islandBandHeight),
            ),
            child: IndexedStack(
              index: _index,
              children: List.generate(4, _buildTab),
            ),
          ),
          // Frosted Dynamic Island header band with clean status-bar safe offset
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topPad + _islandBandHeight,
            child: FrostedGlassChrome(
              borderBottom: true,
              child: const SizedBox.expand(),
            ),
          ),
          // Unconstrained morphing Dynamic Island pill that expands smoothly downward
          Positioned(
            top: topPad,
            left: 0,
            right: 0,
            child: const DynamicIslandBanner(),
          ),
        ],
      ),
      bottomNavigationBar: FrostedGlassChrome(
        borderTop: true,
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _selectTab,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.bolt_outlined),
                selectedIcon: Icon(Icons.bolt_rounded),
                label: 'Command',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Calendar',
              ),
              NavigationDestination(
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart_rounded),
                label: 'Analytics',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
