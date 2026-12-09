import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/request_repository.dart';
import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/promotion_model.dart';
import '../models/request_model.dart';
import '../models/rider_model.dart';
import '../providers/location_provider.dart';
import '../providers/order_provider.dart';
import '../providers/pricing_provider.dart';
import '../providers/promotion_provider.dart';
import '../providers/request_provider.dart';
import '../providers/ride_provider.dart';
import '../providers/service_provider.dart';
import '../providers/tracking_provider.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';
import '../widgets/coming_soon_dialog.dart';
import '../widgets/home_map.dart';
import '../widgets/home_sheet.dart';
import '../widgets/measure_size.dart';
import '../widgets/order_actions.dart';
import '../widgets/order_panel.dart';
import '../widgets/ride_options.dart';
import '../widgets/route_entry.dart';
import '../widgets/service_card.dart';
import 'order_detail_screen.dart';

/// A full-screen map that does everything: the services in a sheet that drags
/// between three heights (see [SheetLevels]); asking for a ride (route, then
/// options and price, then the request); and following the errand once a rider
/// has it. It is all the same map.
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

  /// How tall the panel at the bottom is (the options or the order), so the
  /// map keeps its picture clear of it.
  double _panelHeight = 0;

  @override
  void dispose() {
    _sheet.dispose();
    _extent.dispose();
    super.dispose();
  }

  void _open(ServiceType service) {
    switch (service) {
      case ServiceType.send:
      case ServiceType.receive:
        ref.read(rideProvider.notifier).start(service);
      case ServiceType.shopper:
        showComingSoon(
          context,
          title: 'Shopper is coming soon',
          message:
              "We're finishing photo approval and secure payment so you can "
              "trust every purchase. We'll let you know when it's ready.",
        );
      case ServiceType.custom:
        showComingSoon(
          context,
          title: 'Custom requests are coming soon',
          message:
              "Soon you'll be able to ask for anything that doesn't fit "
              'Send, Receive or Shopper.',
        );
    }
  }

  void _setPanel(Size size) {
    if ((size.height - _panelHeight).abs() > 1 && mounted) {
      setState(() => _panelHeight = size.height);
    }
  }

  /// The request is saved: the home page takes over, and a card payment opens.
  Future<void> _placed(PlacedRequest placed) async {
    ref.read(rideProvider.notifier).close();
    if (placed.order.canPay && mounted) {
      await payOrder(context, ref, placed.order);
    }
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

  /// The order being worked on, newest first: anything not finished yet
  /// (waiting for payment, waiting for a rider, or on its way).
  ({OrderModel order, ErrandRequest request})? _inFlight() {
    final requests = {
      for (final r
          in ref.watch(requestsProvider).value ?? const <ErrandRequest>[])
        r.id: r,
    };
    for (final o in ref.watch(ordersProvider).value ?? const <OrderModel>[]) {
      final r = requests[o.requestId];
      if (r != null && !o.stage.isFinished) return (order: o, request: r);
    }
    return null;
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
    final ride = ref.watch(rideProvider);

    // What the map shows depends on what the customer is doing.
    final flight = ride.active ? null : _inFlight();
    final mode = switch (ride.step) {
      RideStep.route => _Mode.route,
      RideStep.options => _Mode.options,
      RideStep.idle => flight == null ? _Mode.browse : _Mode.order,
    };

    // Only follow the rider while the Home tab is the one on screen.
    final onHome = ref.watch(navIndexProvider) == 0;

    // The services sheet is built afresh each time it comes back, at its middle
    // height. Forget where it was dragged to last time, or it would draw the
    // layout for that height instead (a single sideways row, far too low).
    if (mode != _Mode.browse) {
      _low = false;
      if (_extent.value != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _extent.value = null;
        });
      }
    }
    final order = flight?.order;
    final request = flight?.request;
    final location = order != null && onHome
        ? ref.watch(providerLocationProvider(order.id)).value
        : null;
    final orderRoute = order != null && onHome && (request?.hasRoute ?? false)
        ? ref.watch(orderRouteProvider(order.id)).value ?? const <GeoPoint>[]
        : const <GeoPoint>[];
    final riders = ref.watch(ridersProvider).value ?? const <String, Rider>{};

    final rider = location == null || (order?.stage.isFinished ?? true)
        ? null
        : GeoPoint(location.lat, location.lng);
    GeoPoint? pickup, delivery;
    var route = const <GeoPoint>[];
    if (mode == _Mode.options) {
      pickup = GeoPoint(ride.pickup!.lat, ride.pickup!.lng);
      delivery = GeoPoint(ride.delivery!.lat, ride.delivery!.lng);
      final trip = ride.trip;
      final line = trip == null
          ? null
          : ref.watch(quoteProvider(trip)).value?.polyline;
      route = line == null ? const [] : decodePolyline(line);
    } else if (mode == _Mode.order && request != null && request.hasRoute) {
      pickup = GeoPoint(request.pickupLat!, request.pickupLng!);
      delivery = GeoPoint(request.deliveryLat!, request.deliveryLng!);
      route = orderRoute;
    }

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

        // Room kept clear on the map, by mode.
        final padding = switch (mode) {
          _Mode.browse => EdgeInsets.only(
            top: searchBottom,
            bottom: (_low ? low : mid) * height,
          ),
          _Mode.order => EdgeInsets.only(
            top: inset.top + 24,
            bottom: _panelHeight,
          ),
          _Mode.options => EdgeInsets.only(
            top: inset.top + 72,
            bottom: _panelHeight,
          ),
          _Mode.route => EdgeInsets.zero,
        };

        return Stack(
          children: [
            Positioned.fill(
              child: HomeMap(
                padding: padding,
                fitTo: [?pickup, ?delivery],
                me: me,
                rider: rider,
                riderHeading: location?.heading,
                pickup: pickup,
                delivery: delivery,
                route: route,
                controls: (context, button) => mode == _Mode.browse
                    ? _AboveSheet(
                        extent: _extent,
                        levels: levels,
                        screenHeight: height,
                        right: 16,
                        child: button,
                      )
                    : Positioned(
                        right: 16,
                        bottom: _panelHeight + 24,
                        child: button,
                      ),
              ),
            ),
            if (mode == _Mode.browse)
              ..._browse(
                levels: levels,
                mid: mid,
                height: height,
                services: services,
                promotion: promotion,
                cardHeight: cardHeight,
                low: low,
                inset: inset,
              ),
            if (mode == _Mode.options) ...[
              Positioned(
                top: inset.top + 12,
                left: 16,
                child: Material(
                  color: AppColors.surface,
                  shape: const CircleBorder(),
                  elevation: 4,
                  shadowColor: Colors.black38,
                  child: IconButton(
                    key: const Key('ride-back'),
                    tooltip: 'Change the route',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: ref.read(rideProvider.notifier).editRoute,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: MeasureSize(
                  onChange: _setPanel,
                  child: RideOptions(onPlaced: _placed),
                ),
              ),
            ],
            if (mode == _Mode.order && order != null && request != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: MeasureSize(
                  onChange: _setPanel,
                  child: _OrderCard(
                    maxHeight: height * 0.7,
                    bottomInset: inset.bottom,
                    child: OrderPanel(
                      request: request,
                      order: order,
                      assigned: riders[order.providerId],
                      preferred: riders[request.preferredProviderId],
                      eta: etaLabel(
                        stage: order.stage,
                        rider: rider,
                        pickup: pickup,
                        delivery: delivery,
                      ),
                      onDetails: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              OrderDetailScreen(requestId: request.id),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (mode == _Mode.route) const Positioned.fill(child: RouteEntry()),
          ],
        );
      },
    );
  }

  /// The search pill and the services sheet.
  List<Widget> _browse({
    required SheetLevels levels,
    required double mid,
    required double height,
    required List<ServiceType> services,
    required Promotion? promotion,
    required double cardHeight,
    required double low,
    required EdgeInsets inset,
  }) {
    return [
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
    ];
  }
}

/// What the home page is for at the moment.
enum _Mode { browse, route, options, order }

/// The order's card at the bottom of the map: rounded at the top, with the
/// shadow going up, and scrolling inside if it is ever too tall.
class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.maxHeight,
    required this.bottomInset,
    required this.child,
  });

  final double maxHeight;
  final double bottomInset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('order-card'),
      color: AppColors.surface,
      elevation: 12,
      shadowColor: Colors.black,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            bottomInset + HomeSheet.gapAboveNav,
          ),
          child: child,
        ),
      ),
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
    this.right,
  });

  final ValueListenable<double?> extent;
  final SheetLevels levels;
  final double screenHeight;
  final Widget child;
  final double? right;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: extent,
      child: child,
      builder: (context, value, child) {
        final at = value ?? levels.mid;
        return Positioned(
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
                  'What are we moving?',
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
