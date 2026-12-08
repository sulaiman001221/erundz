import 'dart:math' as math;

import '../models/order_model.dart';

/// A point on the map. Kept separate from the Google Maps `LatLng` so the maths
/// here can be tested without any map plugin.
class GeoPoint {
  const GeoPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);

  @override
  String toString() => 'GeoPoint($lat, $lng)';
}

/// Straight-line (great-circle) distance in kilometres.
double distanceKm(GeoPoint a, GeoPoint b) {
  const earthKm = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthKm * math.asin(math.sqrt(h.toDouble()));
}

/// The point [t] of the way from [a] to [b] (0 = a, 1 = b, clamped).
GeoPoint lerpGeo(GeoPoint a, GeoPoint b, double t) {
  final c = t.clamp(0.0, 1.0);
  return GeoPoint(a.lat + (b.lat - a.lat) * c, a.lng + (b.lng - a.lng) * c);
}

/// Moves a marker smoothly from where it is drawn now to each new position,
/// instead of jumping. Pure maths; the map widget drives it with an animation.
class MarkerGlide {
  GeoPoint? _from;
  GeoPoint? _to;

  /// Where the marker is drawn at the moment.
  GeoPoint? shown;

  /// Heads for [target], starting from wherever the marker is drawn now (even
  /// mid-glide). The first position ever seen is shown as is.
  void moveTo(GeoPoint target) {
    final current = shown;
    if (current == null) {
      _from = _to = shown = target;
      return;
    }
    _from = current;
    _to = target;
  }

  /// Positions the marker [t] (0..1) of the way through the current glide.
  GeoPoint? update(double t) {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return shown;
    return shown = lerpGeo(from, to, t);
  }
}

/// Typical urban courier speed used for the rough ETA. There is no routing yet,
/// so this is straight-line distance over an assumed speed: always "approx.".
const assumedSpeedKmh = 30.0;

int etaMinutes(double km) {
  final minutes = km / assumedSpeedKmh * 60;
  return math.max(1, minutes.ceil());
}

String formatDistance(double km) =>
    km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

String _minutes(int m) => m == 1 ? '1 min' : '$m min';

/// The line under the status badge. Null when there's nothing useful to say.
String? etaLabel({
  required OrderStage stage,
  GeoPoint? rider,
  GeoPoint? pickup,
  GeoPoint? delivery,
}) {
  switch (stage) {
    case OrderStage.paid:
      return 'Finding a rider near you...';
    case OrderStage.accepted:
      if (rider == null || pickup == null) {
        return 'Your rider is on the way to pick up.';
      }
      final km = distanceKm(rider, pickup);
      return 'Rider is ${formatDistance(km)} from pickup · approx. ${_minutes(etaMinutes(km))}';
    case OrderStage.pickedUp:
      return 'Your item is picked up. Heading to you next.';
    case OrderStage.onTheWay:
      if (rider == null || delivery == null) return 'Your item is on its way.';
      final km = distanceKm(rider, delivery);
      return 'Arriving in approx. ${_minutes(etaMinutes(km))} · ${formatDistance(km)} away';
    case OrderStage.delivered:
    case OrderStage.completed:
      return 'Delivered.';
    case OrderStage.unpaid:
    case OrderStage.cancelled:
    case OrderStage.refundDue:
      return null;
  }
}

/// A camera centre and zoom that fit both points on a map [mapWidthDp] wide,
/// with room around them.
({GeoPoint center, double zoom}) cameraToFit(
  GeoPoint a,
  GeoPoint b, {
  double mapWidthDp = 340,
}) {
  final center = GeoPoint((a.lat + b.lat) / 2, (a.lng + b.lng) / 2);
  final span = math.max((a.lat - b.lat).abs(), (a.lng - b.lng).abs());
  if (span < 0.0005) return (center: center, zoom: 15);
  // Visible degrees at zoom z = 360 * width / 256 / 2^z; leave 50% margin.
  mapWidthDp = math.max(mapWidthDp, 100); // never log a zero or negative width
  final zoom = (math.log(360 * mapWidthDp / 256 / (span * 1.5)) / math.ln2)
      .floorToDouble();
  return (center: center, zoom: zoom.clamp(3.0, 16.0));
}
