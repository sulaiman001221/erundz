import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/request_model.dart';

/// What the customer gets back after asking: the request, plus the order the
/// database created for it (this is what they pay).
class PlacedRequest {
  const PlacedRequest({required this.request, required this.order});

  final ErrandRequest request;
  final OrderModel order;
}

abstract class RequestRepository {
  /// Live list of the customer's requests, newest first.
  Stream<List<ErrandRequest>> watchRequests(String userId);

  /// Live list of the customer's orders, newest first.
  Stream<List<OrderModel>> watchOrders(String userId);

  /// Saves the request. The database creates its order (price split 80/20).
  Future<PlacedRequest> create(RequestModel request);

  /// Cancels a still-pending request (server enforces ownership + status).
  Future<void> cancel(String requestId);
}

class SupabaseRequestRepository implements RequestRepository {
  SupabaseRequestRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<List<ErrandRequest>> watchRequests(String userId) => _client
      .from('requests')
      .stream(primaryKey: ['id'])
      .eq('customer_id', userId)
      .order('created_at', ascending: false)
      .map((rows) => rows.map(ErrandRequest.fromJson).toList());

  @override
  Stream<List<OrderModel>> watchOrders(String userId) => _client
      .from('orders')
      .stream(primaryKey: ['id'])
      .eq('customer_id', userId)
      .order('created_at', ascending: false)
      .map((rows) => rows.map(OrderModel.fromJson).toList());

  @override
  Future<PlacedRequest> create(RequestModel request) async {
    final row = await _client
        .from('requests')
        .insert(request.toInsertJson())
        .select()
        .single();
    final created = ErrandRequest.fromJson(row);

    // A trigger made the order in the same transaction, so it's already there.
    final orderRow = await _client
        .from('orders')
        .select()
        .eq('request_id', created.id)
        .single();
    return PlacedRequest(
      request: created,
      order: OrderModel.fromJson(orderRow),
    );
  }

  @override
  Future<void> cancel(String requestId) async {
    await _client.rpc('cancel_request', params: {'p_request_id': requestId});
  }
}
