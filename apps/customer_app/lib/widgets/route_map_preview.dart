import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/env.dart';
import '../models/errand_request.dart';
import '../utils/map_style.dart';
import 'map_icons.dart';

/// Small map with the pickup and delivery pins, so the customer can see the
/// coordinates we saved. Only shown when the app has a Maps key and the request
/// has both locations.
class RouteMapPreview extends ConsumerWidget {
  const RouteMapPreview({super.key, required this.request});

  final ErrandRequest request;

  bool get _show => Env.googleMapsApiKey.isNotEmpty && request.hasRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_show) return const SizedBox.shrink();
    final icons = ref.watch(mapIconsProvider).value;

    final pickup = LatLng(request.pickupLat!, request.pickupLng!);
    final delivery = LatLng(request.deliveryLat!, request.deliveryLng!);
    final center = LatLng(
      (pickup.latitude + delivery.latitude) / 2,
      (pickup.longitude + delivery.longitude) / 2,
    );
    final span = math.max(
      (pickup.latitude - delivery.latitude).abs(),
      (pickup.longitude - delivery.longitude).abs(),
    );
    // Roughly 340dp of map is visible; leave 50% margin around the pins.
    final zoom = span < 0.0005
        ? 15.0
        : (math.log(478 / (span * 1.5)) / math.ln2).floorToDouble().clamp(
            3.0,
            16.0,
          );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 150,
          child: GoogleMap(
            key: const Key('route-map'),
            style: erundzMapStyle,
            initialCameraPosition: CameraPosition(target: center, zoom: zoom),
            liteModeEnabled: true, // a cheap static map, no gestures needed
            zoomControlsEnabled: false,
            zoomGesturesEnabled: false,
            scrollGesturesEnabled: false,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            myLocationButtonEnabled: false,
            mapToolbarEnabled: false,
            markers: {
              Marker(
                markerId: const MarkerId('pickup'),
                position: pickup,
                infoWindow: const InfoWindow(title: 'Pickup'),
                icon: icons?.pickup ?? BitmapDescriptor.defaultMarker,
                anchor: const Offset(0.5, 0.5),
              ),
              Marker(
                markerId: const MarkerId('delivery'),
                position: delivery,
                infoWindow: const InfoWindow(title: 'Delivery'),
                icon: icons?.delivery ?? BitmapDescriptor.defaultMarker,
                anchor: const Offset(0.5, 0.5),
              ),
            },
          ),
        ),
      ),
    );
  }
}
