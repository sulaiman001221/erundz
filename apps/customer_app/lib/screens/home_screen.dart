import 'dart:math' as math;

import 'package:flutter/foundation.dart';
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
import '../widgets/home_sheet.dart';
import '../widgets/service_card.dart';
import 'custom_form_screen.dart';
import 'order_detail_screen.dart';
import 'receive_form_screen.dart';
import 'send_form_screen.dart';
import 'shopper_form_screen.dart';

/// A full-screen map with the search bar floating on it and the services in a
/// sheet that drags between three heights (see [SheetLevels]).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _searchTop = 24.0;
  static const _searchHeight = 56.0;

  /// Map left showing under the search bar when the sheet is in the middle.
  static const _mapStrip = 76.0;

  final _sheet = DraggableScrollableController();

  /// The sheet's height as a fraction of the screen; null until it is moved.
  final _extent = ValueNotifier<double?>(null);

  /// Whether the sheet is down at its single row (the map has more room).
  bool _low = false;

  @override
  void dispose() {
    _sheet.dispose();
    _extent.dispose();
    super.dispose();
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

  /// Tapping the handle: up one level, or back to the middle from the top.
  void _step(SheetLevels levels) {
    final position = levels.position(_extent.value ?? levels.mid);
    final target = position < -0.5
        ? levels.mid
        : (position > 0.5 ? levels.mid : SheetLevels.full);
    _sheet.animateTo(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // A real phone can build the first frame before it knows the screen size
    // (0 x 0). Nothing here can be laid out then; wait for the real size.
    if (MediaQuery.sizeOf(context).width <= 0) return const SizedBox.expand();
    final services = ref.watch(servicesProvider);
    // Errors and loading both mean "no promo"; it must never block home.
    final promotions =
        ref.watch(promotionsProvider).value ?? const <Promotion>[];
    final promotion = promotions.isEmpty ? null : promotions.first;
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
    final route = active != null && onHome && (activeRequest?.hasRoute ?? false)
        ? ref.watch(orderRouteProvider(active.id)).value ?? const <GeoPoint>[]
        : const <GeoPoint>[];

    final rider = location == null
        ? null
        : GeoPoint(location.lat, location.lng);
    final delivery = activeRequest != null && activeRequest.hasRoute
        ? GeoPoint(activeRequest.deliveryLat!, activeRequest.deliveryLng!)
        : null;

    final inset = MediaQuery.paddingOf(context);
    final textScale = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (height <= 0) return const SizedBox.expand();

        // Everything in the sheet apart from the cards.
        final chrome =
            SheetHandle.height +
            (promotion == null ? 0 : PromoStrip.height + 14) +
            textScale.scale(22) * 1.45 +
            12 +
            inset.bottom +
            HomeSheet.gapAboveNav;
        final searchBottom = inset.top + _searchTop + _searchHeight;
        final tallest = height - searchBottom - _mapStrip;
        // Shorter cards on a small screen, so all four fit in the middle.
        final cardHeight = ((tallest - chrome - 14) / 2).clamp(
          124.0,
          ServiceCard.height,
        );
        final ceiling = math.max(0.3, math.min(0.9, tallest / height));
        final mid = math.max(
          0.3,
          math.min((chrome + cardHeight * 2 + 14) / height, ceiling),
        );
        final low = math.max(
          0.15,
          math.min((chrome + cardHeight) / height, mid - 0.08),
        );
        final levels = SheetLevels(low: low, mid: mid);

        final order = active;
        final request = activeRequest;

        return Stack(
          children: [
            Positioned.fill(
              child: HomeMap(
                padding: EdgeInsets.only(
                  top: searchBottom,
                  bottom: (_low ? low : mid) * height,
                ),
                fitRoute: _low,
                me: me,
                rider: rider,
                riderHeading: location?.heading,
                delivery: delivery,
                route: route,
                controls: (context, button) => _AboveSheet(
                  extent: _extent,
                  levels: levels,
                  screenHeight: height,
                  right: 16,
                  child: button,
                ),
              ),
            ),
            Positioned(
              top: inset.top + _searchTop,
              left: 16,
              right: 16,
              child: ValueListenableBuilder<double?>(
                valueListenable: _extent,
                builder: (context, extent, child) =>
                    levels.position(extent ?? mid) > 0.6
                    ? const SizedBox.shrink() // the sheet has its own by then
                    : child!,
                child: _SearchPill(onTap: () => _open(ServiceType.send)),
              ),
            ),
            if (order != null && request != null)
              _AboveSheet(
                extent: _extent,
                levels: levels,
                screenHeight: height,
                left: 16,
                right: 80,
                child: _RiderCard(
                  order: order,
                  eta: etaLabel(
                    stage: order.stage,
                    rider: rider,
                    pickup: request.hasRoute
                        ? GeoPoint(request.pickupLat!, request.pickupLng!)
                        : null,
                    delivery: delivery,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderDetailScreen(requestId: request.id),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: NotificationListener<DraggableScrollableNotification>(
                onNotification: (notification) {
                  _extent.value = notification.extent;
                  final isLow = levels.position(notification.extent) < -0.5;
                  if (isLow != _low) setState(() => _low = isLow);
                  return false;
                },
                child: DraggableScrollableSheet(
                  controller: _sheet,
                  initialChildSize: mid,
                  minChildSize: low,
                  maxChildSize: SheetLevels.full,
                  snap: true,
                  snapSizes: [mid],
                  builder: (context, scrollController) =>
                      ValueListenableBuilder<double?>(
                        valueListenable: _extent,
                        builder: (context, extent, _) => HomeSheet(
                          scrollController: scrollController,
                          levels: levels,
                          extent: extent ?? mid,
                          services: services,
                          promotion: promotion,
                          cardHeight: cardHeight,
                          onOpen: _open,
                          onHandleTap: () => _step(levels),
                          search: _SearchPill(
                            flat: true,
                            onTap: () => _open(ServiceType.send),
                          ),
                        ),
                      ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Keeps something just above the sheet as it moves, and hides it once the
/// sheet is on its way to covering the map.
class _AboveSheet extends StatelessWidget {
  const _AboveSheet({
    required this.extent,
    required this.levels,
    required this.screenHeight,
    required this.child,
    this.left,
    this.right,
  });

  final ValueListenable<double?> extent;
  final SheetLevels levels;
  final double screenHeight;
  final Widget child;
  final double? left;
  final double? right;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: extent,
      child: child,
      builder: (context, value, child) {
        final at = value ?? levels.mid;
        return Positioned(
          left: left,
          right: right,
          // Clear of Google's logo, which sits right above the sheet.
          bottom: at * screenHeight + 24,
          child: Visibility(visible: levels.position(at) < 0.1, child: child!),
        );
      },
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap, this.flat = false});

  final VoidCallback onTap;

  /// Inside the sheet it is a grey field; over the map it floats.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: flat ? AppColors.background : AppColors.surface,
      elevation: flat ? 0 : 6,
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
