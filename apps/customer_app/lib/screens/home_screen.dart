import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/request_model.dart';
import '../models/promotion_model.dart';
import '../providers/promotion_provider.dart';
import '../providers/service_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/service_card.dart';
import 'custom_form_screen.dart';
import 'receive_form_screen.dart';
import 'send_form_screen.dart';
import 'shopper_form_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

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
    // Errors and loading both mean "no promo card"; it must never block home.
    final promotions =
        ref.watch(promotionsProvider).value ?? const <Promotion>[];

    return SafeArea(
      bottom: false,
      child: ListView(
        // The shell extends the body behind the floating nav, so the bottom
        // inset already includes the nav's real height on any device.
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          40 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const _Header(),
          const SizedBox(height: 20),
          _SearchPill(onTap: () => _open(context, ServiceType.send)),
          const SizedBox(height: 18),
          if (promotions.isNotEmpty) ...[
            _PromoCard(promotion: promotions.first),
            const SizedBox(height: 18),
          ],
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
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          'Pick a service',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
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
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          children: [
            Icon(Icons.navigation_rounded, size: 20, color: AppColors.text),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Any plans today?',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.grayText,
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
  const _PromoCard({required this.promotion});

  final Promotion promotion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.cardTop, AppColors.cardBottom],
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
              Text(
                promotion.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                promotion.description,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.onLight,
                  minimumSize: const Size(118, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Promo codes arrive with payments (Stage 3).',
                    ),
                  ),
                ),
                child: Text(promotion.cta),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
