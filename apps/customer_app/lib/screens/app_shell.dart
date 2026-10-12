import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/service_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/bottom_nav.dart';
import 'home_screen.dart';

/// Tab host: Home is real, Activity and Profile are placeholders in Stage 1.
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

    return Scaffold(
      // Body draws behind the floating pill; the nav's measured height is
      // folded into MediaQuery padding, so no fixed offsets are needed.
      extendBody: true,
      bottomNavigationBar: FloatingBottomNav(
        items: _items,
        currentIndex: index,
        onTap: ref.read(navIndexProvider.notifier).select,
      ),
      body: IndexedStack(
        index: index,
        children: const [
          HomeScreen(),
          _Placeholder(icon: Icons.receipt_long_outlined, title: 'Activity'),
          _Placeholder(icon: Icons.person_outline_rounded, title: 'Profile'),
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: AppColors.gray),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text('Coming soon', style: TextStyle(color: AppColors.gray)),
        ],
      ),
    );
  }
}
