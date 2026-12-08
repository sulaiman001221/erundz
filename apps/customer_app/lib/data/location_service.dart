import 'package:geolocator/geolocator.dart';

import '../utils/geo.dart';

abstract class LocationService {
  /// Where the phone is now, or null if location is off or not allowed. Asks
  /// for permission the first time. Never throws.
  Future<GeoPoint?> current();
}

class DeviceLocationService implements LocationService {
  @override
  Future<GeoPoint?> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final position =
          await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 8),
            ),
          );
      return GeoPoint(position.latitude, position.longitude);
    } catch (_) {
      return null; // the map just stays on its default area
    }
  }
}
