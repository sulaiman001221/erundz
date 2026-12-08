import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import '../models/rider_model.dart';
import 'auth_provider.dart';
import 'live_refresh_provider.dart';
import 'request_provider.dart';

/// The customer's orders, live: status, payment and rider progress.
final ordersProvider = StreamProvider<List<OrderModel>>((ref) {
  final userId = ref.watch(sessionProvider).value;
  ref.watch(liveRefreshProvider); // resubscribe + refetch after a reconnect
  if (userId == null) return const Stream.empty();
  return ref.watch(requestRepositoryProvider).watchOrders(userId);
});

/// Names and photos of the customer's riders, by provider id. Fetched again
/// only when a rider the app hasn't seen appears on an order.
final ridersProvider = FutureProvider<Map<String, Rider>>((ref) async {
  final ids = ref.watch(
    ordersProvider.select((orders) {
      final seen = {
        for (final o in orders.value ?? const <OrderModel>[]) ?o.providerId,
      }.toList()..sort();
      return seen.join(',');
    }),
  );
  if (ids.isEmpty) return const {};
  return ref.watch(requestRepositoryProvider).riders();
});
