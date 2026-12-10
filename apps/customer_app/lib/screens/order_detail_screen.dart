import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tracking_repository.dart';
import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/rider_model.dart';
import '../models/tracking_models.dart';
import '../providers/live_refresh_provider.dart';
import '../providers/order_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/request_provider.dart';
import '../providers/tracking_provider.dart';
import '../utils/app_theme.dart';
import '../utils/dates.dart';
import '../utils/geo.dart';
import '../widgets/home_map.dart';
import '../widgets/order_panel.dart';
import '../widgets/order_timeline.dart';
import '../widgets/reconnecting_banner.dart';

/// One order, live: a full-screen map with the rider moving (like the home
/// page), and under it a sheet with the status, an approximate ETA, the trip
/// and the timeline. Everything updates through Supabase Realtime; closing the
/// screen cancels its subscriptions.
class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.requestId});

  final String requestId;

  /// While the order's own streams are in an error state we retry this often.
  static const retryEvery = Duration(seconds: 6);

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  Timer? _retry;
  final _extent = ValueNotifier<double>(_rest);

  @override
  void initState() {
    super.initState();
    _retry = Timer.periodic(OrderDetailScreen.retryEvery, (_) {
      final order = ref.read(orderForRequestProvider(widget.requestId));
      if (order == null) return;
      final stuck =
          ref.read(orderEventsProvider(order.id)).hasError ||
          ref.read(providerLocationProvider(order.id)).hasError;
      final online = ref.read(reachabilityProvider).value ?? false;
      if (stuck && online) ref.read(liveRefreshProvider.notifier).bump();
    });
  }

  @override
  void dispose() {
    _retry?.cancel();
    _extent.dispose();
    super.dispose();
  }

  ErrandRequest? _requestFor(AsyncValue<List<ErrandRequest>> requests) {
    for (final r in requests.value ?? const <ErrandRequest>[]) {
      if (r.id == widget.requestId) return r;
    }
    return null;
  }

  /// The sheet's resting height, as a fraction of the screen.
  static const _rest = 0.46;

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(requestsProvider);
    final request = _requestFor(requests);
    final order = ref.watch(orderForRequestProvider(widget.requestId));

    if (request == null || order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Order')),
        body: Center(
          child: requests.isLoading || ref.watch(ordersProvider).isLoading
              ? const CircularProgressIndicator()
              : const Text("We can't find this order."),
        ),
      );
    }

    final events = ref.watch(orderEventsProvider(order.id));
    final location = ref.watch(providerLocationProvider(order.id));
    final online = ref.watch(reachabilityProvider).value ?? true;
    final route = request.hasRoute
        ? ref.watch(orderRouteProvider(order.id)).value ?? const <GeoPoint>[]
        : const <GeoPoint>[];
    final reconnecting =
        !online ||
        events.hasError ||
        location.hasError ||
        ref.watch(ordersProvider).hasError;

    final stage = order.stage;
    final finished = stage.isFinished;
    final riders = ref.watch(ridersProvider).value ?? const <String, Rider>{};
    final assigned = riders[order.providerId];
    final preferred = riders[request.preferredProviderId];

    final riderLoc = finished ? null : location.value;
    final rider = riderLoc == null
        ? null
        : GeoPoint(riderLoc.lat, riderLoc.lng);
    final pickup = request.hasRoute
        ? GeoPoint(request.pickupLat!, request.pickupLng!)
        : null;
    final delivery = request.hasRoute
        ? GeoPoint(request.deliveryLat!, request.deliveryLng!)
        : null;
    final eta = finished
        ? null
        : etaLabel(
            stage: stage,
            rider: rider,
            pickup: pickup,
            delivery: delivery,
          );
    final history = events.value ?? const <OrderEvent>[];

    final inset = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          return Stack(
            children: [
              // The whole screen is the map, as on the home page.
              Positioned.fill(
                child: HomeMap(
                  padding: EdgeInsets.only(
                    top: inset.top + 72,
                    bottom: height * _rest,
                  ),
                  fitTo: [?pickup, ?delivery],
                  rider: rider,
                  riderHeading: riderLoc?.heading,
                  pickup: pickup,
                  delivery: delivery,
                  route: route,
                  controls: (context, button) => ValueListenableBuilder<double>(
                    valueListenable: _extent,
                    builder: (context, extent, child) => Positioned(
                      right: 16,
                      bottom: extent * height + 24,
                      child: Visibility(visible: extent < 0.75, child: child!),
                    ),
                    child: button,
                  ),
                ),
              ),
              Positioned(
                top: inset.top + 12,
                left: 16,
                child: Material(
                  color: AppColors.surface,
                  shape: const CircleBorder(),
                  elevation: 4,
                  shadowColor: Colors.black38,
                  child: IconButton(
                    key: const Key('order-back'),
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  _extent.value = n.extent;
                  return false;
                },
                child: DraggableScrollableSheet(
                  initialChildSize: _rest,
                  minChildSize: 0.2,
                  maxChildSize: 0.92,
                  snap: true,
                  snapSizes: const [_rest],
                  builder: (context, controller) => DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(30),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.24),
                          blurRadius: 28,
                          offset: const Offset(0, -6),
                        ),
                      ],
                    ),
                    child: Material(
                      color: AppColors.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(30),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListView(
                        controller: controller,
                        // It is a short list: build all of it.
                        scrollCacheExtent: const ScrollCacheExtent.pixels(3000),
                        padding: EdgeInsets.fromLTRB(
                          20,
                          10,
                          20,
                          28 + inset.bottom,
                        ),
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 5,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceHigh,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (reconnecting) const ReconnectingBanner(),
                          OrderPanel(
                            request: request,
                            order: order,
                            assigned: assigned,
                            preferred: preferred,
                            eta: eta,
                          ),
                          const SizedBox(height: 18),
                          _Card(
                            children: [
                              _Row(
                                'Item',
                                request.description,
                                last: !request.hasInstructions,
                              ),
                              if (request.hasInstructions)
                                _Row(
                                  'Instructions',
                                  request.specialInstructions!,
                                  last: true,
                                ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          const Text(
                            'Progress',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 14),
                          OrderTimeline(order: order, events: history),
                          Text(
                            '${request.displayId} · ${dayAndTime(request.createdAt)}',
                            style: const TextStyle(
                              color: AppColors.gray,
                              fontSize: 13,
                            ),
                          ),
                          // Compiled out of release builds (kDebugMode is a
                          // constant).
                          if (kDebugMode && _simulatable(stage)) ...[
                            const SizedBox(height: 12),
                            _SimulatorPanel(order: order, preferred: preferred),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static bool _simulatable(OrderStage s) =>
      s != OrderStage.completed &&
      s != OrderStage.cancelled &&
      s != OrderStage.refundDue;
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(children: children),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: const TextStyle(color: AppColors.gray)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// DEV ONLY. Plays a fake rider through the order. Remove with the
/// `simulate-provider` function before any release.
class _SimulatorPanel extends ConsumerStatefulWidget {
  const _SimulatorPanel({required this.order, this.preferred});

  final OrderModel order;

  /// The rider a rebooking asked for.
  final Rider? preferred;

  @override
  ConsumerState<_SimulatorPanel> createState() => _SimulatorPanelState();
}

class _SimulatorPanelState extends ConsumerState<_SimulatorPanel> {
  bool _busy = false;
  bool _preferredBusy = false;

  String get _label => switch (widget.order.stage) {
    OrderStage.unpaid => 'Simulate payment + rider (dev)',
    OrderStage.requested || OrderStage.paid => 'Simulate rider (dev)',
    _ => 'Resume simulation (dev)',
  };

  Future<void> _run() async {
    setState(() => _busy = true);
    String message;
    try {
      final result = await ref
          .read(trackingRepositoryProvider)
          .simulateProvider(
            widget.order.id,
            markPaid: widget.order.stage == OrderStage.unpaid,
            preferredBusy: _preferredBusy,
          );
      message = switch (result) {
        SimulatorResult.started =>
          'Simulation started. Watch it for about 2 minutes.',
        SimulatorResult.resumed => 'Simulation resumed.',
        SimulatorResult.alreadyRunning => 'The simulation is already running.',
        SimulatorResult.done => 'This order is already complete.',
      };
    } on TrackingException catch (e) {
      message = switch (e.code) {
        'disabled' => 'The simulator is switched off on the server.',
        'unpaid' => 'Pay for the order first.',
        'no_coordinates' => 'This order has no map coordinates.',
        _ => "Couldn't start the simulation (${e.code}).",
      };
    } catch (_) {
      message = "Couldn't reach the server.";
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DEV TOOLS',
            style: TextStyle(
              color: AppColors.gray,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          if (widget.preferred != null && widget.order.providerId == null)
            SwitchListTile(
              key: const Key('preferred-busy-switch'),
              contentPadding: EdgeInsets.zero,
              title: Text('Pretend ${widget.preferred!.firstName} is busy'),
              value: _preferredBusy,
              onChanged: (v) => setState(() => _preferredBusy = v),
            ),
          OutlinedButton(
            key: const Key('simulate-button'),
            onPressed: _busy ? null : _run,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppColors.text,
              side: const BorderSide(color: AppColors.border),
            ),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_label),
          ),
        ],
      ),
    );
  }
}
