import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/env.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';
import 'gliding_point.dart';
import 'map_icons.dart';
import 'route_line.dart';

/// The map that fills the home page (and the order screen). It centres on the
/// customer; with a trip it shows the pickup, the delivery and the road
/// between, and when an order has a rider it shows the motorcycle moving
/// towards the delivery.
class HomeMap extends ConsumerStatefulWidget {
  const HomeMap({
    super.key,
    required this.padding,
    required this.controls,
    this.fitTo = const [],
    this.route = const [],
    this.me,
    this.rider,
    this.riderHeading,
    this.pickup,
    this.delivery,
  });

  /// Keeps the camera (and Google's logo) clear of whatever floats over the
  /// map.
  final EdgeInsets padding;

  /// Places the re-centre button (it rides on top of the sheet).
  final Widget Function(BuildContext context, Widget button) controls;

  /// The camera frames these points whenever they change (and when the
  /// padding does); with none it stays on the customer.
  final List<GeoPoint> fitTo;

  /// The road of the trip, drawn as a line.
  final List<GeoPoint> route;
  final GeoPoint? me;
  final GeoPoint? rider;
  final double? riderHeading;
  final GeoPoint? pickup;
  final GeoPoint? delivery;

  /// Shown until we know where the customer is: Cosmo City, our launch area.
  static const fallback = GeoPoint(-26.0213, 27.9290);

  static const _streetZoom = 16.0;

  @override
  ConsumerState<HomeMap> createState() => _HomeMapState();
}

class _HomeMapState extends ConsumerState<HomeMap> {
  GoogleMapController? _map;

  @override
  void didUpdateWidget(HomeMap old) {
    super.didUpdateWidget(old);
    final pointsChanged = !listEquals(old.fitTo, widget.fitTo);
    final roomChanged =
        (old.padding.bottom - widget.padding.bottom).abs() > 2 ||
        (old.padding.top - widget.padding.top).abs() > 2;
    final riderAppeared = old.rider == null && widget.rider != null;
    final meAppeared = old.me == null && widget.me != null;
    if (widget.fitTo.isEmpty) {
      if (riderAppeared || meAppeared) _recentre();
    } else if (pointsChanged || roomChanged) {
      // After the map has taken its new padding.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _recentre();
      });
    }
  }

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  Future<void> _recentre() async {
    final map = _map;
    if (map == null) return;
    final points = widget.fitTo;
    try {
      if (points.length >= 2) {
        await map.animateCamera(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: LatLng(
                points.map((p) => p.lat).reduce(math.min),
                points.map((p) => p.lng).reduce(math.min),
              ),
              northeast: LatLng(
                points.map((p) => p.lat).reduce(math.max),
                points.map((p) => p.lng).reduce(math.max),
              ),
            ),
            56,
          ),
        );
      } else {
        await map.animateCamera(
          CameraUpdate.newLatLngZoom(
            _ll(
              points.isNotEmpty
                  ? points.first
                  : (widget.rider ?? widget.me ?? HomeMap.fallback),
            ),
            HomeMap._streetZoom,
          ),
        );
      }
    } catch (_) {
      // The map isn't laid out yet (or is gone); the next change tries again.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (Env.googleMapsApiKey.isEmpty) {
      return const ColoredBox(
        color: AppColors.surfaceHigh,
        child: Center(
          child: Text(
            'Map preview unavailable',
            style: TextStyle(color: AppColors.gray),
          ),
        ),
      );
    }

    final icons = ref.watch(mapIconsProvider).value;

    return Stack(
      children: [
        GlidingPoint(
          target: widget.rider,
          route: widget.route,
          builder: (context, rider, heading) => GoogleMap(
            key: const Key('home-map'),
            polylines: routeLines(widget.route),
            padding: widget.padding,
            initialCameraPosition: CameraPosition(
              target: _ll(widget.me ?? HomeMap.fallback),
              zoom: HomeMap._streetZoom,
            ),
            onMapCreated: (controller) {
              _map = controller;
              _recentre();
              // A second go, once the first frame has been laid out.
              Future<void>.delayed(const Duration(milliseconds: 500), () {
                if (mounted) _recentre();
              });
            },
            myLocationEnabled: widget.me != null,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            tiltGesturesEnabled: false,
            markers: {
              if (rider != null)
                Marker(
                  markerId: const MarkerId('rider'),
                  position: _ll(rider),
                  icon: icons?.rider ?? BitmapDescriptor.defaultMarker,
                  rotation: heading ?? widget.riderHeading ?? 0,
                  flat: true,
                  anchor: const Offset(0.5, 0.5),
                  zIndexInt: 3,
                ),
              if (widget.pickup != null)
                Marker(
                  markerId: const MarkerId('pickup'),
                  position: _ll(widget.pickup!),
                  icon: icons?.pickup ?? BitmapDescriptor.defaultMarker,
                  anchor: const Offset(0.5, 0.5),
                ),
              if (widget.delivery != null)
                Marker(
                  markerId: const MarkerId('delivery'),
                  position: _ll(widget.delivery!),
                  icon: icons?.delivery ?? BitmapDescriptor.defaultMarker,
                  anchor: const Offset(0.5, 0.5),
                ),
            },
          ),
        ),
        widget.controls(
          context,
          Material(
            color: AppColors.surface,
            shape: const CircleBorder(),
            elevation: 4,
            shadowColor: Colors.black38,
            child: IconButton(
              tooltip: 'Centre the map',
              icon: const Icon(Icons.my_location_rounded),
              onPressed: _recentre,
            ),
          ),
        ),
      ],
    );
  }
}
