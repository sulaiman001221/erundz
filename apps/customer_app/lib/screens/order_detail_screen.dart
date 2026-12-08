import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tracking_repository.dart';
import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../providers/live_refresh_provider.dart';
import '../providers/order_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/request_provider.dart';
import '../providers/tracking_provider.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';
import '../utils/money.dart';
import '../widgets/order_timeline.dart';
import '../widgets/reconnecting_banner.dart';
import '../widgets/tracking_map.dart';

/// One order, live: status, a map with the rider moving, an approximate ETA,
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
    super.dispose();
  }

  ErrandRequest? _requestFor(AsyncValue<List<ErrandRequest>> requests) {
    for (final r in requests.value ?? const <ErrandRequest>[]) {
      if (r.id == widget.requestId) return r;
    }
    return null;
  }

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
    final riderLoc = location.value;
    final rider = riderLoc == null
        ? null
        : GeoPoint(riderLoc.lat, riderLoc.lng);
    final pickup = request.hasRoute
        ? GeoPoint(request.pickupLat!, request.pickupLng!)
        : null;
    final delivery = request.hasRoute
        ? GeoPoint(request.deliveryLat!, request.deliveryLng!)
        : null;
    final eta = etaLabel(
      stage: stage,
      rider: rider,
      pickup: pickup,
      delivery: delivery,
    );

    return Scaffold(
      appBar: AppBar(title: Text(request.displayId)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (reconnecting) const ReconnectingBanner(),
          Row(
            children: [
              Container(
                key: const Key('stage-badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: stage.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  stage.label,
                  style: TextStyle(
                    color: stage.color,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                formatRand(order.customerAmountCents),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          if (eta != null) ...[
            const SizedBox(height: 10),
            Text(
              eta,
              key: const Key('eta-label'),
              style: const TextStyle(color: AppColors.grayText, height: 1.3),
            ),
          ],
          const SizedBox(height: 16),
          if (pickup != null && delivery != null) ...[
            TrackingMap(
              pickup: pickup,
              delivery: delivery,
              rider: rider,
              riderHeading: riderLoc?.heading,
              route: route,
            ),
            const SizedBox(height: 16),
          ],
          _Card(
            children: [
              _Row('From', request.pickupAddress),
              _Row('To', request.deliveryAddress),
              _Row('Item', request.description),
              if (request.hasInstructions)
                _Row('Instructions', request.specialInstructions!, last: true)
              else
                const SizedBox.shrink(),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Progress',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          OrderTimeline(order: order, events: events.value ?? const []),
          // Compiled out of release builds (kDebugMode is a constant).
          if (kDebugMode && _simulatable(stage)) ...[
            const SizedBox(height: 8),
            _SimulatorPanel(order: order),
          ],
        ],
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
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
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
  const _SimulatorPanel({required this.order});

  final OrderModel order;

  @override
  ConsumerState<_SimulatorPanel> createState() => _SimulatorPanelState();
}

class _SimulatorPanelState extends ConsumerState<_SimulatorPanel> {
  bool _busy = false;

  String get _label => switch (widget.order.stage) {
    OrderStage.unpaid => 'Simulate payment + rider (dev)',
    OrderStage.paid => 'Simulate rider (dev)',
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
