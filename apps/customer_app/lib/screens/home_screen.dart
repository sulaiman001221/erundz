import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/request_model.dart';
import '../providers/order_provider.dart';
import '../providers/service_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/order_tile.dart';
import '../widgets/service_card.dart';
import 'custom_form_screen.dart';
import 'receive_form_screen.dart';
import 'send_form_screen.dart';
import 'shopper_form_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenMenu});

  final VoidCallback onOpenMenu;

  static const _radii = {
    ServiceType.send: BorderRadius.only(
      topLeft: Radius.circular(36),
      topRight: Radius.circular(16),
      bottomRight: Radius.circular(36),
      bottomLeft: Radius.circular(16),
    ),
    ServiceType.receive: BorderRadius.only(
      topLeft: Radius.circular(16),
      topRight: Radius.circular(36),
      bottomRight: Radius.circular(16),
      bottomLeft: Radius.circular(36),
    ),
    ServiceType.shopper: BorderRadius.only(
      topLeft: Radius.circular(16),
      topRight: Radius.circular(36),
      bottomRight: Radius.circular(16),
      bottomLeft: Radius.circular(36),
    ),
    ServiceType.custom: BorderRadius.only(
      topLeft: Radius.circular(36),
      topRight: Radius.circular(16),
      bottomRight: Radius.circular(36),
      bottomLeft: Radius.circular(16),
    ),
  };

  void _open(BuildContext context, ServiceType service) {
    final Widget screen = switch (service) {
      ServiceType.send => const SendFormScreen(),
      ServiceType.receive => const ReceiveFormScreen(),
      ServiceType.shopper => const ShopperFormScreen(),
      ServiceType.custom => const CustomFormScreen(),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(servicesProvider);
    final orders = ref.watch(orderProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
        children: [
          _Header(onOpenMenu: onOpenMenu),
          const SizedBox(height: 20),
          _SearchPill(onTap: () => _open(context, ServiceType.send)),
          const SizedBox(height: 18),
          const _PromoCard(),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 16,
            childAspectRatio: 0.95,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final s in services)
                ServiceCard(
                  service: s,
                  borderRadius: _radii[s]!,
                  onTap: () => _open(context, s),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Recent orders',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          for (final order in orders) ...[
            OrderTile(order: order),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onOpenMenu});

  final VoidCallback onOpenMenu;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              label: 'Open menu',
              child: GestureDetector(
                onTap: onOpenMenu,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.menu_rounded, color: AppColors.ink),
                ),
              ),
            ),
          ),
          const Text(
            'Pick a service',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          children: [
            Icon(Icons.navigation_rounded, size: 20, color: AppColors.ink),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Any plans today?',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.purpleLight, AppColors.purple],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 0,
            bottom: 0,
            child: Icon(
              Icons.card_giftcard_rounded,
              size: 84,
              color: Colors.white.withValues(alpha: 0.18),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Weekly Special',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Get 20% off on your first grocery delivery today!',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.purple,
                  minimumSize: const Size(118, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Promo codes arrive with payments (Stage 3).'),
                  ),
                ),
                child: const Text('Claim Now'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
