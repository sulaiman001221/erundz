import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import '../models/request_model.dart';
import '../utils/mock_data.dart';

final orderProvider = NotifierProvider<OrderNotifier, List<OrderModel>>(
  OrderNotifier.new,
);

class OrderNotifier extends Notifier<List<OrderModel>> {
  @override
  List<OrderModel> build() => MockData.recentOrders;

  /// Stage 1: creates the order locally. Stage 2/3 will write it to Supabase.
  OrderModel place(RequestModel request) {
    final nextId = state.fold<int>(1000, (m, o) => o.id > m ? o.id : m) + 1;
    final order = OrderModel(
      id: nextId,
      category: _categoryFor(request),
      from: request.service == ServiceType.shopper
          ? request.storeName
          : request.pickup,
      to: request.delivery,
      status: OrderStatus.pending,
      budget: request.budget,
    );
    state = [order, ...state];
    return order;
  }

  static String _categoryFor(RequestModel r) {
    if (r.service == ServiceType.shopper) return 'Personal Shop';
    return r.hasInstructions ? 'Personal Convenience' : 'Instant Courier';
  }
}
