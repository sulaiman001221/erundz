import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/promotion_model.dart';
import '../models/request_model.dart';
import '../providers/location_provider.dart';
import '../providers/order_provider.dart';
import '../providers/promotion_provider.dart';
import '../providers/request_provider.dart';
import '../providers/service_provider.dart';
import '../providers/tracking_provider.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';
import '../widgets/home_map.dart';
import '../widgets/service_card.dart';
import 'custom_form_screen.dart';
import 'order_detail_screen.dart';
import 'receive_form_screen.dart';
import 'send_form_screen.dart';
import 'shopper_form_screen.dart';

/// A full-screen map with the search bar floating on it and the services in a
/// panel along the bottom, scrolling sideways.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _panelKey = GlobalKey();
  double _panelHeight = 300;

  /// The map needs to know how much of it the panel covers. Measured, so it
  /// follows the device's text size and gesture bar.
  void _measurePanel() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final height = _panelKey.currentContext?.size?.height;
      if (mounted && height != null && (height - _panelHeight).abs() > 0.5) {
        setState(() => _panelHeight = height);
      }
    });
  }

  void _open(ServiceType service) {
    final Widget screen = switch (service) {
      ServiceType.send => const SendFormScreen(),
      ServiceType.receive => const ReceiveFormScreen(),
      ServiceType.shopper => const ShopperFormScreen(),
      ServiceType.custom => const CustomFormScreen(),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    // A real phone can build the first frame before it knows the screen size
    // (0 x 0). Nothing here can be laid out then; wait for the real size.
    if (MediaQuery.sizeOf(context).width <= 0) return const SizedBox.expand();
    _measurePanel();
    final services = ref.watch(servicesProvider);
    // Errors and loading both mean "no promo"; it must never block home.
    final promotions =
        ref.watch(promotionsProvider).value ?? const <Promotion>[];
    final me = ref.watch(currentLocationProvider).value;

    // The order a rider is working on right now, if any.
    OrderModel? active;
    for (final o in ref.watch(ordersProvider).value ?? const <OrderModel>[]) {
      if (o.stage.riderActive) {
        active = o;
        break;
      }
    }
    ErrandRequest? activeRequest;
    for (final r
        in ref.watch(requestsProvider).value ?? const <ErrandRequest>[]) {
      if (r.id == active?.requestId) activeRequest = r;
    }
    // Only follow the rider while the Home tab is the one on screen.
    final onHome = ref.watch(navIndexProvider) == 0;
    final location = active != null && onHome
        ? ref.watch(providerLocationProvider(active.id)).value
        : null;

    final rider = location == null
        ? null
        : GeoPoint(location.lat, location.lng);
    final delivery = activeRequest != null && activeRequest.hasRoute
        ? GeoPoint(activeRequest.deliveryLat!, activeRequest.deliveryLng!)
        : null;
    final top = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        Positioned.fill(
          child: HomeMap(
            // The panel's rounded top overlaps the map slightly.
            padding: EdgeInsets.only(top: top + 76, bottom: _panelHeight),
            me: me,
            rider: rider,
            riderHeading: location?.heading,
            delivery: delivery,
          ),
        ),
        Positioned(
          top: top + 12,
          left: 16,
          right: 16,
          child: _SearchPill(onTap: () => _open(ServiceType.send)),
        ),
        if (active != null && activeRequest != null)
          Positioned(
            left: 16,
            right: 80,
            bottom: _panelHeight + 12,
            child: _RiderCard(
              order: active,
              eta: etaLabel(
                stage: active.stage,
                rider: rider,
                pickup: activeRequest.hasRoute
                    ? GeoPoint(
                        activeRequest.pickupLat!,
                        activeRequest.pickupLng!,
                      )
                    : null,
                delivery: delivery,
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      OrderDetailScreen(requestId: activeRequest!.id),
                ),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _ServicePanel(
            key: _panelKey,
            services: services,
            promotion: promotions.isEmpty ? null : promotions.first,
            onOpen: _open,
          ),
        ),
      ],
    );
  }
}

class _ServicePanel extends StatelessWidget {
  const _ServicePanel({
    super.key,
    required this.services,
    required this.promotion,
    required this.onOpen,
  });

  final List<ServiceType> services;
  final Promotion? promotion;
  final ValueChanged<ServiceType> onOpen;

  static const _gap = 14.0;
  static const _side = 20.0;

  /// How much of the third card shows, to say "swipe for more".
  static const _peek = 30.0;

  static const _leftRound = BorderRadius.only(
    topLeft: Radius.circular(36),
    topRight: Radius.circular(16),
    bottomRight: Radius.circular(36),
    bottomLeft: Radius.circular(16),
  );
  static const _rightRound = BorderRadius.only(
    topLeft: Radius.circular(16),
    topRight: Radius.circular(36),
    bottomRight: Radius.circular(16),
    bottomLeft: Radius.circular(36),
  );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = (width - _side - _gap * 2 - _peek) / 2;
    // The shell draws the body behind the floating nav, so this inset is the
    // nav's real height: the cards sit just above it on any device.
    final navInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('service-panel'),
      padding: EdgeInsets.only(top: 18, bottom: navInset + 2),
      decoration: BoxDecoration(
        // Off-white, not white: the riders' white helmets must stay visible.
        color: AppColors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (promotion != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(_side, 0, _side, 14),
              child: _PromoStrip(promotion: promotion!),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: _side),
            child: Text(
              'Pick a service',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            key: const Key('service-scroller'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(_side, 0, _side, 12),
            child: Row(
              children: [
                for (var i = 0; i < services.length; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  SizedBox(
                    width: cardWidth,
                    child: ServiceCard(
                      service: services[i],
                      borderRadius: i.isEven ? _leftRound : _rightRound,
                      onTap: () => onOpen(services[i]),
                    ),
                  ),
                ],
              ],
            ),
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
    return Material(
      color: AppColors.surface,
      elevation: 6,
      shadowColor: Colors.black38,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 17),
          child: Row(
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
      ),
    );
  }
}

/// Floats above the panel while a rider is working on an order.
class _RiderCard extends StatelessWidget {
  const _RiderCard({
    required this.order,
    required this.eta,
    required this.onTap,
  });

  final OrderModel order;
  final String? eta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('rider-card'),
      color: AppColors.text,
      elevation: 6,
      shadowColor: Colors.black45,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.two_wheeler_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.stage.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (eta != null)
                      Text(
                        eta!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white70),
            ],
          ),
        ),
      ),
    );
  }
}

/// A slim promotion row, so it takes as little of the map as possible. Not
/// shown at all when there are no promotions.
class _PromoStrip extends StatelessWidget {
  const _PromoStrip({required this.promotion});

  final Promotion promotion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppColors.cardTop, AppColors.cardBottom],
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.card_giftcard_rounded, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  promotion.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  promotion.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.onLight,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Promo codes are coming soon.')),
            ),
            child: Text(promotion.cta),
          ),
        ],
      ),
    );
  }
}
