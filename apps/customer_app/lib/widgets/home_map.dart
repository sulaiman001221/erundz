import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/env.dart';
import '../utils/app_theme.dart';
import '../utils/geo.dart';
import 'gliding_point.dart';
import 'map_icons.dart';
import 'route_line.dart';

/// The map that fills the home page. It centres on the customer, and when an
/// order has a rider it shows the motorcycle moving towards the delivery.
class HomeMap extends ConsumerStatefulWidget {
  const HomeMap({
    super.key,
    required this.padding,
    required this.controls,
    this.fitRoute = false,
    this.route = const [],
    this.me,
    this.rider,
    this.riderHeading,
    this.delivery,
  });

  /// Keeps the camera (and Google's logo) clear of the search bar and panel.
  final EdgeInsets padding;

  /// Places the re-centre button (it rides on top of the sheet).
  final Widget Function(BuildContext context, Widget button) controls;

  /// True when enough map is showing to fit the rider and the destination
  /// together; otherwise the camera just stays on the rider.
  final bool fitRoute;

  /// The active order's road route.
  final List<GeoPoint> route;
  final GeoPoint? me;
  final GeoPoint? rider;
  final double? riderHeading;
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
    // Move the camera when something first appears; after that the customer is
    // free to look around.
    final riderAppeared = old.rider == null && widget.rider != null;
    final meAppeared = old.me == null && widget.me != null;
    final roomChanged = old.fitRoute != widget.fitRoute && widget.rider != null;
    if (riderAppeared || (meAppeared && widget.rider == null)) _recentre();
    if (roomChanged) {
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
    final rider = widget.rider;
    final delivery = widget.delivery;
    if (widget.fitRoute && rider != null && delivery != null) {
      await map.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(
              math.min(rider.lat, delivery.lat),
              math.min(rider.lng, delivery.lng),
            ),
            northeast: LatLng(
              math.max(rider.lat, delivery.lat),
              math.max(rider.lng, delivery.lng),
            ),
          ),
          48,
        ),
      );
    } else {
      await map.animateCamera(
        CameraUpdate.newLatLngZoom(
          _ll(rider ?? widget.me ?? HomeMap.fallback),
          HomeMap._streetZoom,
        ),
      );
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
            polylines: rider == null ? const {} : routeLines(widget.route),
            padding: widget.padding,
            initialCameraPosition: CameraPosition(
              target: _ll(widget.me ?? HomeMap.fallback),
              zoom: HomeMap._streetZoom,
            ),
            onMapCreated: (controller) {
              _map = controller;
              _recentre();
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
              if (rider != null && widget.delivery != null)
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
