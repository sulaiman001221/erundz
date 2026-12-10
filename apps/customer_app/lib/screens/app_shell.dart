import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auto_simulator.dart';
import '../providers/ride_provider.dart';
import '../providers/service_provider.dart';
import '../widgets/bottom_nav.dart';
import '../widgets/connection_watcher.dart';
import 'activity_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

/// Tab host: Home, Activity and Profile.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const _items = [
    NavItem('Home', Icons.home_outlined, Icons.home_rounded),
    NavItem('Activity', Icons.receipt_long_outlined, Icons.receipt_long),
    NavItem('Profile', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(navIndexProvider);
    ref.watch(autoSimulatorProvider); // dev only: plays the rider
    // The nav steps aside while a ride is being asked for.
    final asking = ref.watch(rideProvider.select((s) => s.active));

    return Scaffold(
      // Body draws behind the floating pill; the nav's measured height is
      // folded into MediaQuery padding, so no fixed offsets are needed.
      extendBody: true,
      bottomNavigationBar: asking
          ? null
          : FloatingBottomNav(
              items: _items,
              currentIndex: index,
              onTap: ref.read(navIndexProvider.notifier).select,
            ),
      body: ConnectionWatcher(
        child: IndexedStack(
          index: index,
          children: const [HomeScreen(), ActivityScreen(), ProfileScreen()],
        ),
      ),
    );
  }
}
