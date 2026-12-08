import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/location_service.dart';
import '../utils/geo.dart';

final locationServiceProvider = Provider<LocationService>(
  (ref) => DeviceLocationService(),
);

/// The customer's position for the home map (null if unavailable).
final currentLocationProvider = FutureProvider<GeoPoint?>(
  (ref) => ref.watch(locationServiceProvider).current(),
);
