import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/tracking_models.dart';

class TrackingException implements Exception {
  const TrackingException(this.code);

  /// Server error code, e.g. `disabled`, `unpaid`, `no_coordinates`.
  final String code;

  @override
  String toString() => 'TrackingException($code)';
}

/// What the dev simulator did with a request.
enum SimulatorResult { started, resumed, alreadyRunning, done }

abstract class TrackingRepository {
  /// The order's history, oldest first. Live.
  Stream<List<OrderEvent>> watchEvents(String orderId);

  /// The provider's latest position, or null until there is one. Live.
  Stream<ProviderLocation?> watchProviderLocation(String orderId);

  /// The order's road route as an encoded polyline, or null if there isn't
  /// one. Never throws.
  Future<String?> fetchRoute(String orderId);

  /// DEV ONLY. Plays a fake provider through the order (see the
  /// `simulate-provider` function). With [markPaid] it also records a dev
  /// payment first, so the flow works before Paystack is set up. With
  /// [preferredBusy] the rebooked rider is treated as unavailable. Throws
  /// [TrackingException].
  Future<SimulatorResult> simulateProvider(
    String orderId, {
    bool markPaid = false,
    bool preferredBusy = false,
  });
}

class SupabaseTrackingRepository implements TrackingRepository {
  SupabaseTrackingRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<List<OrderEvent>> watchEvents(String orderId) => _client
      .from('order_events')
      .stream(primaryKey: ['id'])
      .eq('order_id', orderId)
      .order('created_at')
      .map((rows) => rows.map(OrderEvent.fromJson).toList());

  @override
  Stream<ProviderLocation?> watchProviderLocation(String orderId) => _client
      .from('provider_locations')
      .stream(primaryKey: ['order_id', 'provider_id'])
      .eq('order_id', orderId)
      .map(
        (rows) => rows.isEmpty ? null : ProviderLocation.fromJson(rows.first),
      );

  @override
  Future<String?> fetchRoute(String orderId) async {
    try {
      final res = await _client.functions.invoke(
        'order-route',
        body: {'order_id': orderId},
      );
      final data = res.data;
      return data is Map ? data['polyline'] as String? : null;
    } catch (_) {
      return null; // no line on the map; everything else still works
    }
  }

  @override
  Future<SimulatorResult> simulateProvider(
    String orderId, {
    bool markPaid = false,
    bool preferredBusy = false,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'simulate-provider',
        body: {
          'order_id': orderId,
          if (markPaid) 'mark_paid': true,
          if (preferredBusy) 'preferred_busy': true,
        },
      );
      final data = res.data;
      return switch (data is Map ? data['status'] : null) {
        'started' => SimulatorResult.started,
        'resumed' => SimulatorResult.resumed,
        'already_running' => SimulatorResult.alreadyRunning,
        'done' => SimulatorResult.done,
        _ => throw const TrackingException('bad_response'),
      };
    } on FunctionException catch (e) {
      final details = e.details;
      throw TrackingException(
        details is Map && details['error'] is String
            ? details['error'] as String
            : 'http_${e.status}',
      );
    }
  }
}
