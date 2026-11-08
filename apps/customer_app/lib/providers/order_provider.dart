import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import 'auth_provider.dart';
import 'request_provider.dart';

/// The customer's orders (created server-side once a provider accepts).
final ordersProvider = StreamProvider<List<OrderModel>>((ref) {
  final userId = ref.watch(sessionProvider).value;
  if (userId == null) return const Stream.empty();
  return ref.watch(requestRepositoryProvider).watchOrders(userId);
});
