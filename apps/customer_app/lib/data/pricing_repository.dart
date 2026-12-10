import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/geo.dart';

/// A price the server is offering for one trip. The request carries [id], and
/// the database takes the amount from the quote, not from the app.
class Quote {
  const Quote({
    required this.id,
    required this.priceCents,
    required this.convenienceCents,
    required this.distanceM,
    required this.durationS,
    this.polyline,
  });

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    id: json['quote_id'] as String,
    priceCents: (json['price_cents'] as num).toInt(),
    convenienceCents: (json['convenience_cents'] as num).toInt(),
    distanceM: (json['distance_m'] as num).toInt(),
    durationS: (json['duration_s'] as num).toInt(),
    polyline: json['polyline'] as String?,
  );

  final String id;
  final int priceCents;

  /// Added when there are special instructions.
  final int convenienceCents;
  final int distanceM;
  final int durationS;

  /// The road for this trip (encoded polyline), if it was worked out.
  final String? polyline;

  int total({required bool withInstructions}) =>
      priceCents + (withInstructions ? convenienceCents : 0);
}

class QuoteException implements Exception {
  const QuoteException(this.code);

  /// Server error code, e.g. `too_many`.
  final String code;

  @override
  String toString() => 'QuoteException($code)';
}

abstract class PricingRepository {
  /// Throws [QuoteException].
  Future<Quote> quote(GeoPoint pickup, GeoPoint delivery);

  /// What rebooking this request costs today, in cents.
  Future<int> rebookPrice(String requestId);
}

class SupabasePricingRepository implements PricingRepository {
  SupabasePricingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Quote> quote(GeoPoint pickup, GeoPoint delivery) async {
    try {
      final res = await _client.functions.invoke(
        'quote',
        body: {
          'pickup': {'lat': pickup.lat, 'lng': pickup.lng},
          'delivery': {'lat': delivery.lat, 'lng': delivery.lng},
        },
      );
      return Quote.fromJson(res.data as Map<String, dynamic>);
    } on FunctionException catch (e) {
      final details = e.details;
      throw QuoteException(
        details is Map && details['error'] is String
            ? details['error'] as String
            : 'http_${e.status}',
      );
    } catch (_) {
      throw const QuoteException('unreachable');
    }
  }

  @override
  Future<int> rebookPrice(String requestId) async {
    final price = await _client.rpc(
      'rebook_price',
      params: {'p_request_id': requestId},
    );
    return (price as num).toInt();
  }
}
