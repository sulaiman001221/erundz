import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
import '../utils/money.dart';
import '../widgets/avatars.dart';
import '../widgets/order_actions.dart';
import '../widgets/order_timeline.dart';
import '../widgets/reconnecting_banner.dart';
import '../widgets/route_ladder.dart';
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
    final finished = stage.isFinished;
    final riders = ref.watch(ridersProvider).value ?? const <String, Rider>{};
    final assigned = riders[order.providerId];
    final preferred = riders[request.preferredProviderId];
    final note = _riderNote(request, order, assigned, preferred);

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
    // Once it's over the badge says how it ended.
    final eta = finished
        ? null
        : etaLabel(
            stage: stage,
            rider: rider,
            pickup: pickup,
            delivery: delivery,
          );
    final history = events.value ?? const <OrderEvent>[];
    DateTime? reachedAt(String status) {
      for (final e in history) {
        if (e.status == status) return e.createdAt;
      }
      return null;
    }

    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            finished ? 'Delivery details' : 'Your delivery',
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 14),
          if (reconnecting) const ReconnectingBanner(),
          if (pickup != null && delivery != null) ...[
            TrackingMap(
              pickup: pickup,
              delivery: delivery,
              rider: rider,
              riderHeading: riderLoc?.heading,
              route: route,
              height: finished ? 200 : 300,
            ),
            const SizedBox(height: 18),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      assigned == null
                          ? '${request.service.label} delivery'
                          : '${request.service.label} with '
                                '${assigned.firstName}',
                      key: const Key('order-headline'),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${dayAndTime(request.createdAt)} · '
                      '${formatRand(order.customerAmountCents)} · '
                      '${order.paymentStatus.label}',
                      style: const TextStyle(color: AppColors.grayText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (assigned != null)
                RiderAvatar(rider: assigned)
              else
                ServiceThumb(service: request.service),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 10),
            Text(
              note,
              key: const Key('rider-note'),
              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              key: const Key('stage-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
          ),
          if (eta != null) ...[
            const SizedBox(height: 10),
            Text(
              eta,
              key: const Key('eta-label'),
              style: const TextStyle(color: AppColors.grayText, height: 1.3),
            ),
          ],
          if (finished) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('rebook-button'),
              onPressed: () => rebook(context, request),
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Rebook'),
            ),
          ],
          if (order.canPay) ...[
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('pay-now-button'),
              onPressed: () => payOrder(context, ref, order),
              child: Text('Pay ${formatRand(order.customerAmountCents)}'),
            ),
          ],
          if (!finished && request.canCancel)
            TextButton(
              key: const Key('cancel-button'),
              onPressed: () =>
                  cancelRequest(context, ref, request.id, paid: order.isPaid),
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('Cancel'),
            ),
          const SizedBox(height: 18),
          _Card(
            children: [
              RouteLadder(
                from: request.pickupAddress,
                to: request.deliveryAddress,
                fromTime: reachedAt('picked_up'),
                toTime: reachedAt('delivered'),
              ),
              const Divider(height: 28, color: AppColors.border),
              _Row('Item', request.description, last: !request.hasInstructions),
              if (request.hasInstructions)
                _Row('Instructions', request.specialInstructions!, last: true),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Progress',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          OrderTimeline(order: order, events: history),
          Text(
            request.displayId,
            style: const TextStyle(color: AppColors.gray, fontSize: 13),
          ),
          // Compiled out of release builds (kDebugMode is a constant).
          if (kDebugMode && _simulatable(stage)) ...[
            const SizedBox(height: 12),
            _SimulatorPanel(order: order, preferred: preferred),
          ],
        ],
      ),
    );
  }

  /// On a rebooking, says what became of "ask the same rider".
  static String? _riderNote(
    ErrandRequest request,
    OrderModel order,
    Rider? assigned,
    Rider? preferred,
  ) {
    if (request.preferredProviderId == null) return null;
    final first = preferred?.firstName ?? 'your last rider';
    if (order.providerId == null) {
      return order.stage.isFinished ? null : "We're asking $first first.";
    }
    if (order.providerId == request.preferredProviderId) {
      return '$first again, as you asked.';
    }
    final other = assigned?.firstName ?? 'another rider';
    return "$first wasn't available, so $other took it.";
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
