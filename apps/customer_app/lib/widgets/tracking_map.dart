import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/env.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';

/// Pickup, delivery and the rider on a Google map. The rider marker glides
/// between positions rather than jumping.
class TrackingMap extends StatefulWidget {
  const TrackingMap({
    super.key,
    required this.pickup,
    required this.delivery,
    this.rider,
    this.height = 280,
  });

  final GeoPoint pickup;
  final GeoPoint delivery;
  final GeoPoint? rider;
  final double height;

  /// How long one glide takes: a little under the 2 s between updates, so the
  /// marker is always still moving when the next position arrives.
  static const glideDuration = Duration(milliseconds: 1900);

  /// Redraw at most this often while gliding; the map plugin crosses a
  /// platform channel for every marker update.
  static const minRepaintGap = Duration(milliseconds: 66);

  /// The map needs the Maps key; builds without it show a placeholder.
  static bool get available => Env.googleMapsApiKey.isNotEmpty;

  @override
  State<TrackingMap> createState() => _TrackingMapState();
}

class _TrackingMapState extends State<TrackingMap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _glide = MarkerGlide();
  DateTime _lastPaint = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TrackingMap.glideDuration,
    )..addListener(_onTick);
    final rider = widget.rider;
    if (rider != null) _glide.moveTo(rider);
  }

  @override
  void didUpdateWidget(TrackingMap old) {
    super.didUpdateWidget(old);
    final rider = widget.rider;
    if (rider != null && rider != old.rider) {
      _glide.moveTo(rider);
      _controller.forward(from: 0);
    }
  }

  void _onTick() {
    final now = DateTime.now();
    final finished = _controller.value >= 1;
    if (!finished && now.difference(_lastPaint) < TrackingMap.minRepaintGap) {
      return;
    }
    _lastPaint = now;
    setState(() => _glide.update(_controller.value));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  @override
  Widget build(BuildContext context) {
    if (!TrackingMap.available) {
      return Container(
        height: widget.height,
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

    final camera = cameraToFit(
      widget.pickup,
      widget.delivery,
      mapWidthDp: MediaQuery.sizeOf(context).width - 40,
    );
    final rider = _glide.shown;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: widget.height,
        child: GoogleMap(
          key: const Key('tracking-map'),
          initialCameraPosition: CameraPosition(
            target: _ll(camera.center),
            zoom: camera.zoom,
          ),
          // The page scrolls, so the map must claim touches on it for pan/zoom.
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
              position: _ll(widget.pickup),
              infoWindow: const InfoWindow(title: 'Pickup'),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueAzure,
              ),
            ),
            Marker(
              markerId: const MarkerId('delivery'),
              position: _ll(widget.delivery),
              infoWindow: const InfoWindow(title: 'Delivery'),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRed,
              ),
            ),
            if (rider != null)
              Marker(
                markerId: const MarkerId('rider'),
                position: _ll(rider),
                infoWindow: const InfoWindow(title: 'Your rider'),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueGreen,
                ),
                zIndexInt: 3,
              ),
          },
        ),
      ),
    );
  }
}
