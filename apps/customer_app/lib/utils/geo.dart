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

/// Compass direction from [a] to [b] in degrees (0 = north, 90 = east).
double bearingBetween(GeoPoint a, GeoPoint b) {
  double rad(double d) => d * math.pi / 180;
  final y = math.sin(rad(b.lng - a.lng)) * math.cos(rad(b.lat));
  final x =
      math.cos(rad(a.lat)) * math.sin(rad(b.lat)) -
      math.sin(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.cos(rad(b.lng - a.lng));
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

/// Google's encoded polyline format -> points.
List<GeoPoint> decodePolyline(String encoded) {
  final points = <GeoPoint>[];
  var i = 0, lat = 0, lng = 0;
  int next() {
    var shift = 0, result = 0, byte = 0;
    do {
      byte = encoded.codeUnitAt(i++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20 && i < encoded.length);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (i < encoded.length) {
    lat += next();
    lng += next();
    points.add(GeoPoint(lat / 1e5, lng / 1e5));
  }
  return points;
}

/// Where on [route] the point [p] is: which segment, how far along it, and how
/// far off the road it is.
({int segment, double t, double offKm}) _locate(
  List<GeoPoint> route,
  GeoPoint p,
) {
  var best = (segment: 0, t: 0.0, offKm: double.infinity);
  final squash = math.cos(p.lat * math.pi / 180);
  for (var i = 0; i < route.length - 1; i++) {
    final a = route[i];
    final b = route[i + 1];
    final dx = (b.lng - a.lng) * squash, dy = b.lat - a.lat;
    final len = dx * dx + dy * dy;
    final t = len == 0
        ? 0.0
        : (((p.lng - a.lng) * squash * dx + (p.lat - a.lat) * dy) / len).clamp(
            0.0,
            1.0,
          );
    final off = distanceKm(p, lerpGeo(a, b, t));
    if (off < best.offKm) best = (segment: i, t: t, offKm: off);
  }
  return best;
}

/// The way from [from] to [to] following [route], so a marker goes round the
/// bends instead of cutting across them. A straight hop if there is no route,
/// either point is off it, or the move is backwards along it.
List<GeoPoint> pathBetween(
  List<GeoPoint> route,
  GeoPoint from,
  GeoPoint to, {
  double maxOffKm = 0.08,
}) {
  if (route.length < 2) return [from, to];
  final a = _locate(route, from);
  final b = _locate(route, to);
  if (a.offKm > maxOffKm || b.offKm > maxOffKm) return [from, to];
  if (b.segment < a.segment || (b.segment == a.segment && b.t < a.t)) {
    return [from, to];
  }
  return [from, for (var i = a.segment + 1; i <= b.segment; i++) route[i], to];
}

/// The point [t] (0..1, by distance) along [path], and the direction of travel
/// there (null if the path doesn't move).
({GeoPoint point, double? heading}) pointAlong(List<GeoPoint> path, double t) {
  if (path.length < 2) return (point: path.first, heading: null);
  final legs = [
    for (var i = 0; i < path.length - 1; i++) distanceKm(path[i], path[i + 1]),
  ];
  var left = t.clamp(0.0, 1.0) * legs.fold(0.0, (sum, l) => sum + l);
  var i = 0;
  while (i < legs.length - 1 && left > legs[i]) {
    left -= legs[i];
    i++;
  }
  final share = legs[i] == 0 ? 1.0 : left / legs[i];
  return (
    point: lerpGeo(path[i], path[i + 1], share),
    heading: legs[i] == 0 ? null : bearingBetween(path[i], path[i + 1]),
  );
}

/// Moves a marker smoothly from where it is drawn now to each new position,
/// instead of jumping. Pure maths; the map widget drives it with an animation.
class MarkerGlide {
  List<GeoPoint> _path = const [];

  /// Where the marker is drawn at the moment.
  GeoPoint? shown;

  /// Which way it is travelling; null until it has moved.
  double? heading;

  /// Heads for [target], starting from wherever the marker is drawn now (even
  /// mid-glide), along [route] if there is one. The first position ever seen is
  /// shown as is.
  void moveTo(GeoPoint target, {List<GeoPoint> route = const []}) {
    final current = shown;
    if (current == null) {
      shown = target;
      _path = [target];
      return;
    }
    _path = pathBetween(route, current, target);
  }

  /// Positions the marker [t] (0..1) of the way through the current glide.
  GeoPoint? update(double t) {
    if (_path.length < 2) return shown;
    final step = pointAlong(_path, t);
    heading = step.heading ?? heading;
    return shown = step.point;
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
    case OrderStage.requested:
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
