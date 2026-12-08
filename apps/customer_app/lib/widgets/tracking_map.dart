import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/env.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';
import 'gliding_point.dart';
import 'map_icons.dart';
import 'route_line.dart';

/// Pickup, delivery and the rider on a Google map. The rider is a motorcycle
/// that glides between positions and turns the way it's travelling.
class TrackingMap extends ConsumerWidget {
  const TrackingMap({
    super.key,
    required this.pickup,
    required this.delivery,
    this.rider,
    this.riderHeading,
    this.route = const [],
    this.height = 320,
  });

  final GeoPoint pickup;
  final GeoPoint delivery;
  final GeoPoint? rider;
  final double? riderHeading;
  final double height;

  /// The road from pickup to delivery; drawn, and followed by the rider.
  final List<GeoPoint> route;

  /// The map needs the Maps key; builds without it show a placeholder.
  static bool get available => Env.googleMapsApiKey.isNotEmpty;

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!available) {
      return Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Map unavailable in this build',
          style: TextStyle(color: AppColors.gray),
        ),
      );
    }

    final icons = ref.watch(mapIconsProvider).value;
    final camera = cameraToFit(
      pickup,
      delivery,
      mapWidthDp: MediaQuery.sizeOf(context).width - 40,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: height,
        child: GlidingPoint(
          target: rider,
          route: route,
          builder: (context, shown, heading) => GoogleMap(
            key: const Key('tracking-map'),
            polylines: routeLines(route),
            initialCameraPosition: CameraPosition(
              target: _ll(camera.center),
              zoom: camera.zoom,
            ),
            // The page scrolls, so the map must claim touches on it to pan.
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
            },
            zoomControlsEnabled: false,
            myLocationButtonEnabled: false,
            mapToolbarEnabled: false,
            tiltGesturesEnabled: false,
            markers: {
              Marker(
                markerId: const MarkerId('pickup'),
                position: _ll(pickup),
                infoWindow: const InfoWindow(title: 'Pickup'),
                icon: icons?.pickup ?? BitmapDescriptor.defaultMarker,
                anchor: const Offset(0.5, 0.5),
              ),
              Marker(
                markerId: const MarkerId('delivery'),
                position: _ll(delivery),
                infoWindow: const InfoWindow(title: 'Delivery'),
                icon: icons?.delivery ?? BitmapDescriptor.defaultMarker,
                anchor: const Offset(0.5, 0.5),
              ),
              if (shown != null)
                Marker(
                  markerId: const MarkerId('rider'),
                  position: _ll(shown),
                  infoWindow: const InfoWindow(title: 'Your rider'),
                  icon: icons?.rider ?? BitmapDescriptor.defaultMarker,
                  rotation: heading ?? riderHeading ?? 0,
                  flat: true,
                  anchor: const Offset(0.5, 0.5),
                  zIndexInt: 3,
                ),
            },
          ),
        ),
      ),
    );
  }
}
