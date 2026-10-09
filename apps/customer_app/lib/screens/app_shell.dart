import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/service_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/bottom_nav.dart';
import 'home_screen.dart';

/// Tab host: Home is real, Activity and Profile are placeholders in Stage 1.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  static const _items = [
    NavItem('Home', Icons.home_outlined, Icons.home_rounded),
    NavItem('Activity', Icons.receipt_long_outlined, Icons.receipt_long),
    NavItem('Profile', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(navIndexProvider);
    final user = ref.watch(userProvider);

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Erundz',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: AppColors.purple,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Get It Done Your Way',
                  style: TextStyle(color: AppColors.gray),
                ),
                const SizedBox(height: 28),
                Text(
                  user.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(user.phone, style: const TextStyle(color: AppColors.gray)),
              ],
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          IndexedStack(
            index: index,
            children: [
              HomeScreen(
                onOpenMenu: () => _scaffoldKey.currentState?.openDrawer(),
              ),
              const _Placeholder(
                icon: Icons.receipt_long_outlined,
                title: 'Activity',
              ),
              const _Placeholder(
                icon: Icons.person_outline_rounded,
                title: 'Profile',
              ),
            ],
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingBottomNav(
              items: _items,
              currentIndex: index,
              onTap: ref.read(navIndexProvider.notifier).select,
            ),
          ),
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
          Icon(icon, size: 56, color: AppColors.purpleLight),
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
