import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import 'order_provider.dart';
import 'tracking_provider.dart';

/// DEV ONLY. There is no rider app yet, so in debug builds this plays the
/// rider for you: as soon as an order is ready for a rider (a card order the
/// moment it is paid, a cash order the moment it is placed) the simulator
/// takes it and drives it to the door. Nothing to tap.
///
/// Only orders that become ready while the app is open are started, so old
/// orders are left alone. It does nothing in release builds (kDebugMode is a
/// constant), and the server refuses unless SIMULATOR_ENABLED is on. When the
/// rider app exists, delete this file, its use in the app shell and the
/// `simulate-provider` function.
final autoSimulatorProvider = Provider<void>((ref) {
  if (!kDebugMode) return;

  bool ready(OrderModel o) =>
      o.status == 'pending' &&
      !o.isCancelled &&
      o.providerId == null &&
      (o.isPaid || o.isCash);

  final started = <String>{};
  List<OrderModel>? before;

  ref.listen<AsyncValue<List<OrderModel>>>(ordersProvider, (_, next) {
    final orders = next.value;
    if (orders == null) return;
    final was = {for (final o in before ?? const <OrderModel>[]) o.id: o};
    final firstLoad = before == null;
    before = orders;
    if (firstLoad) return;
    for (final o in orders) {
      if (!ready(o) || started.contains(o.id)) continue;
      final old = was[o.id];
      if (old != null && ready(old)) continue; // it was ready before
      started.add(o.id);
      ref
          .read(trackingRepositoryProvider)
          .simulateProvider(o.id)
          .then<void>(
            (_) {},
            onError: (Object _) {
              // Only a dev helper: the order's own screen has a manual button.
              started.remove(o.id);
            },
          );
    }
  });
});
