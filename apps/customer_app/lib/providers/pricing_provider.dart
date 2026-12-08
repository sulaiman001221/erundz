import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/pricing_repository.dart';
import '../utils/geo.dart';

final pricingRepositoryProvider = Provider<PricingRepository>(
  (ref) => SupabasePricingRepository(Supabase.instance.client),
);

/// The price for a trip (pickup, delivery). No automatic retries: each one is
/// a map lookup on the server, and the form offers "Try again".
final quoteProvider = FutureProvider.autoDispose
    .family<Quote, (GeoPoint, GeoPoint)>(
      (ref, trip) =>
          ref.watch(pricingRepositoryProvider).quote(trip.$1, trip.$2),
      retry: (_, _) => null,
    );

/// Today's price for rebooking a request.
final rebookPriceProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, requestId) =>
      ref.watch(pricingRepositoryProvider).rebookPrice(requestId),
  retry: (_, _) => null,
);
