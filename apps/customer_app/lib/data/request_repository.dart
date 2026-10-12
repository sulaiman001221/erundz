import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/request_model.dart';

abstract class RequestRepository {
  /// Live list of the customer's requests, newest first.
  Stream<List<ErrandRequest>> watchRequests(String userId);

  /// Live list of the customer's orders, newest first.
  Stream<List<OrderModel>> watchOrders(String userId);

  Future<ErrandRequest> create(RequestModel request);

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
  Future<ErrandRequest> create(RequestModel request) async {
    final row = await _client
        .from('requests')
        .insert(request.toInsertJson())
        .select()
        .single();
    return ErrandRequest.fromJson(row);
  }

  @override
  Future<void> cancel(String requestId) async {
    await _client.rpc('cancel_request', params: {'p_request_id': requestId});
  }
}
