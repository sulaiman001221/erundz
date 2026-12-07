import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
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
