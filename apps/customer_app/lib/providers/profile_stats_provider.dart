import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import 'order_provider.dart';

/// What Erundz has done for this customer so far, from their orders.
typedef ProfileStats = ({int errands, int km, int riders, int paidCents});

final profileStatsProvider = Provider<ProfileStats>((ref) {
  final orders = ref.watch(ordersProvider).value ?? const <OrderModel>[];
  final done = orders.where(
    (o) => o.stage == OrderStage.delivered || o.stage == OrderStage.completed,
  );
  final metres = done.fold(0, (sum, o) => sum + (o.routeDistanceM ?? 0));
  return (
    errands: done.length,
    km: (metres / 1000).round(),
    riders: {for (final o in done) ?o.providerId}.length,
    // Money that was actually kept: refunds don't count.
    paidCents: orders
        .where((o) => o.isPaid)
        .fold(0, (sum, o) => sum + o.customerAmountCents),
  );
});
