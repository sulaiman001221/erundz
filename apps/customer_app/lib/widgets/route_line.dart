import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../utils/app_theme.dart';
import '../utils/geo.dart';

/// The road route drawn on a map: a black line with a white edge, so it stands
/// out on the colourful map.
Set<Polyline> routeLines(List<GeoPoint> route) {
  if (route.length < 2) return const {};
  final points = [for (final p in route) LatLng(p.lat, p.lng)];
  Polyline line(String id, int width, color, int z) => Polyline(
    polylineId: PolylineId(id),
    points: points,
    width: width,
    color: color,
    zIndex: z,
    jointType: JointType.round,
    startCap: Cap.roundCap,
    endCap: Cap.roundCap,
  );
  return {
    line('route-edge', 9, AppColors.surface, 1),
    line('route', 5, AppColors.text, 2),
  };
}
